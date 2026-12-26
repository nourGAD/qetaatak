#!/usr/bin/env python3
"""Inspect Qetaatak in App Store Connect and optionally invite a TestFlight tester.

Uses the existing ASC_* GitHub Actions secrets. Never prints secret values.
"""
import base64
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.appstoreconnect.apple.com/v1"
BUNDLE_ID = os.environ.get("BUNDLE_ID", "com.Qetaatak")
TESTER_EMAIL = os.environ.get("TESTER_EMAIL", "").strip()
ACTION = os.environ.get("TF_ACTION", "check").strip().lower()


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def make_token() -> str:
    key_id = os.environ["ASC_KEY_ID"]
    issuer = os.environ["ASC_ISSUER_ID"]
    private_key = os.environ["ASC_KEY_P8"]
    now = int(time.time())
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    payload = {
        "iss": issuer,
        "iat": now,
        "exp": now + 15 * 60,
        "aud": "appstoreconnect-v1",
    }
    signing_input = ".".join(
        [
            b64url(json.dumps(header, separators=(",", ":")).encode()),
            b64url(json.dumps(payload, separators=(",", ":")).encode()),
        ]
    ).encode()
    with tempfile.NamedTemporaryFile("w", suffix=".p8", delete=False) as f:
        f.write(private_key)
        if not private_key.endswith("\n"):
            f.write("\n")
        key_path = f.name
    try:
        der = subprocess.check_output(
            ["openssl", "dgst", "-sha256", "-sign", key_path],
            input=signing_input,
        )
    finally:
        os.unlink(key_path)
    # Convert ASN.1 DER ECDSA signature to JOSE raw R||S.
    if len(der) < 8 or der[0] != 0x30:
        raise RuntimeError("Unexpected ECDSA signature format")
    pos = 2
    if der[1] & 0x80:
        pos += der[1] & 0x7F
    if der[pos] != 0x02:
        raise RuntimeError("Unexpected ECDSA signature format")
    r_len = der[pos + 1]
    r = der[pos + 2 : pos + 2 + r_len].lstrip(b"\x00").rjust(32, b"\x00")
    pos += 2 + r_len
    if der[pos] != 0x02:
        raise RuntimeError("Unexpected ECDSA signature format")
    s_len = der[pos + 1]
    s = der[pos + 2 : pos + 2 + s_len].lstrip(b"\x00").rjust(32, b"\x00")
    return signing_input.decode() + "." + b64url(r + s)


TOKEN = make_token()


def request(method, path, body=None, ok_statuses=(200, 201, 204)):
    url = API + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(
        url,
        data=data,
        method=method,
        headers={
            "Authorization": f"Bearer {TOKEN}",
            "Content-Type": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            raw = resp.read().decode()
            return resp.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raw = e.read().decode(errors="replace")
        try:
            parsed = json.loads(raw)
        except Exception:
            parsed = {"raw": raw[:1000]}
        if e.code in ok_statuses:
            return e.code, parsed
        print(f"API {method} {path} -> HTTP {e.code}")
        print(json.dumps(parsed, ensure_ascii=False, indent=2)[:4000])
        return e.code, parsed


def q(params):
    return "?" + urllib.parse.urlencode(params)



def register_bundle_ids():
    for bid, name in [("com.nourgad.sahtein", "Sahtein"), ("app.cvmatch.resume", "CV Match")]:
        status, data = request("GET", "/bundleIds" + q({"filter[identifier]": bid, "limit": 5}))
        rows = data.get("data", []) if status == 200 else []
        if rows:
            print("ALREADY_REGISTERED", bid, rows[0]["id"])
            continue
        body = {"data": {"type": "bundleIds", "attributes": {"identifier": bid, "name": name, "platform": "IOS"}}}
        status, data = request("POST", "/bundleIds", body)
        print("REGISTER", bid, "HTTP", status, json.dumps(data, ensure_ascii=False)[:1500])

def main():
    register_bundle_ids()
    status, apps = request(
        "GET",
        "/apps"
        + q(
            {
                "filter[bundleId]": BUNDLE_ID,
                "fields[apps]": "name,bundleId,sku,primaryLocale",
                "limit": 5,
            }
        ),
    )
    if status != 200 or not apps.get("data"):
        print("App not found for bundle ID", BUNDLE_ID)
        return 1
    app = apps["data"][0]
    app_id = app["id"]
    print("APP", app_id, app["attributes"])

    status, builds = request(
        "GET",
        "/builds"
        + q(
            {
                "filter[app]": app_id,
                "sort": "-uploadedDate",
                "limit": 5,
                "fields[builds]": "version,processingState,uploadedDate,expirationDate,expired,usesNonExemptEncryption,minOsVersion",
            }
        ),
    )
    build_rows = builds.get("data", []) if status == 200 else []
    for b in build_rows:
        print("BUILD", b["id"], b["attributes"])
    if not build_rows:
        print("No builds returned")
        return 1
    build = build_rows[0]

    status, groups = request(
        "GET",
        "/betaGroups"
        + q(
            {
                "filter[app]": app_id,
                "limit": 50,
                "fields[betaGroups]": "name,isInternalGroup,publicLinkEnabled,publicLink,createdDate",
            }
        ),
    )
    group_rows = groups.get("data", []) if status == 200 else []
    for g in group_rows:
        print("GROUP", g["id"], g["attributes"])

    status, testers = request(
        "GET",
        "/betaTesters"
        + q(
            {
                "filter[apps]": app_id,
                "limit": 50,
                "fields[betaTesters]": "firstName,lastName,email,inviteType,state",
            }
        ),
    )
    tester_rows = testers.get("data", []) if status == 200 else []
    for t in tester_rows:
        print("TESTER", t["id"], t["attributes"])

    if ACTION != "invite":
        print("CHECK_ONLY complete")
        return 0
    if not TESTER_EMAIL:
        print("TESTER_EMAIL is required for invite")
        return 2
    if build["attributes"].get("processingState") != "VALID":
        print("Latest build is not VALID yet; invite not sent")
        return 3
    if build["attributes"].get("expired"):
        print("Latest build is expired; invite not sent")
        return 3

    group = next(
        (g for g in group_rows if g["attributes"].get("name") == "Qetaatak Testers"),
        None,
    )
    if group is None:
        status, created = request(
            "POST",
            "/betaGroups",
            {
                "data": {
                    "type": "betaGroups",
                    "attributes": {
                        "name": "Qetaatak Testers",
                        "isInternalGroup": False,
                        "publicLinkEnabled": False,
                    },
                    "relationships": {
                        "app": {"data": {"type": "apps", "id": app_id}}
                    },
                }
            },
        )
        if status not in (200, 201):
            print("Could not create external beta group")
            return 4
        group = created["data"]
        print("GROUP_CREATED", group["id"], group["attributes"])

    # Attach latest valid build to the group. A conflict can mean it is already attached.
    status, _ = request(
        "POST",
        f"/betaGroups/{group['id']}/relationships/builds",
        {"data": [{"type": "builds", "id": build["id"]}]},
        ok_statuses=(200, 201, 204, 409),
    )
    print("BUILD_GROUP_ATTACH_STATUS", status)

    tester = next(
        (
            t
            for t in tester_rows
            if (t["attributes"].get("email") or "").lower() == TESTER_EMAIL.lower()
        ),
        None,
    )
    if tester is None:
        status, created = request(
            "POST",
            "/betaTesters",
            {
                "data": {
                    "type": "betaTesters",
                    "attributes": {
                        "email": TESTER_EMAIL,
                        "firstName": "Nour",
                        "lastName": "Gad",
                    },
                    "relationships": {
                        "betaGroups": {
                            "data": [{"type": "betaGroups", "id": group["id"]}]
                        }
                    },
                }
            },
        )
        if status not in (200, 201):
            print("Could not create/invite beta tester")
            return 5
        tester = created["data"]
        print("TESTER_CREATED", tester["id"], tester["attributes"])
    else:
        status, _ = request(
            "POST",
            f"/betaGroups/{group['id']}/relationships/betaTesters",
            {"data": [{"type": "betaTesters", "id": tester["id"]}]},
            ok_statuses=(200, 201, 204, 409),
        )
        print("TESTER_GROUP_ATTACH_STATUS", status, tester["id"], tester["attributes"])

    # External testing requires a Beta App Description. Create Arabic and English
    # localizations if they do not exist yet.
    status, locs = request(
        "GET",
        "/betaAppLocalizations"
        + q(
            {
                "filter[app]": app_id,
                "limit": 50,
                "fields[betaAppLocalizations]": "locale,description,feedbackEmail,marketingUrl,privacyPolicyUrl",
            }
        ),
    )
    existing_locales = {
        row["attributes"].get("locale") for row in locs.get("data", [])
    } if status == 200 else set()
    descriptions = {
        "ar-SA": (
            "نسخة تجريبية من تطبيق قطعتك لاختبار العروض والكوبونات ومقارنة الأسعار "
            "والمكالمات الصوتية داخل التطبيق قبل الإطلاق على App Store."
        ),
        "en-US": (
            "A beta version of Qetaatak for testing offers, coupons, price comparison, "
            "and in-app voice calls before the App Store launch."
        ),
    }
    for locale, description in descriptions.items():
        if locale in existing_locales:
            print("BETA_APP_LOCALIZATION_EXISTS", locale)
            continue
        status, created = request(
            "POST",
            "/betaAppLocalizations",
            {
                "data": {
                    "type": "betaAppLocalizations",
                    "attributes": {
                        "locale": locale,
                        "description": description,
                        "feedbackEmail": "nour0gad@gmail.com",
                        "marketingUrl": "https://qetaatak.com",
                    },
                    "relationships": {
                        "app": {"data": {"type": "apps", "id": app_id}}
                    },
                }
            },
        )
        print("BETA_APP_LOCALIZATION_CREATE", locale, status)
        if status not in (200, 201):
            print(json.dumps(created, ensure_ascii=False, indent=2)[:3000])

    # Add "What to test" for this build.
    status, build_locs = request(
        "GET",
        "/betaBuildLocalizations"
        + q(
            {
                "filter[build]": build["id"],
                "limit": 50,
                "fields[betaBuildLocalizations]": "locale,whatsNew",
            }
        ),
    )
    existing_build_locales = {
        row["attributes"].get("locale") for row in build_locs.get("data", [])
    } if status == 200 else set()
    whats_new = {
        "ar-SA": "جرّب تسجيل الدخول، تصفح العروض، البحث، والمكالمات الصوتية داخل التطبيق.",
        "en-US": "Test sign-in, browsing offers, search, and in-app voice calls.",
    }
    for locale, text in whats_new.items():
        if locale in existing_build_locales:
            print("BETA_BUILD_LOCALIZATION_EXISTS", locale)
            continue
        status, created = request(
            "POST",
            "/betaBuildLocalizations",
            {
                "data": {
                    "type": "betaBuildLocalizations",
                    "attributes": {"locale": locale, "whatsNew": text},
                    "relationships": {
                        "build": {"data": {"type": "builds", "id": build["id"]}}
                    },
                }
            },
        )
        print("BETA_BUILD_LOCALIZATION_CREATE", locale, status)
        if status not in (200, 201):
            print(json.dumps(created, ensure_ascii=False, indent=2)[:3000])

    # Beta App Review also needs contact/review information.
    status, detail = request("GET", f"/apps/{app_id}/betaAppReviewDetail")
    print("BETA_REVIEW_DETAIL_GET", status)
    print(json.dumps(detail, ensure_ascii=False, indent=2)[:3000])
    detail_id = detail.get("data", {}).get("id", app_id) if status == 200 else app_id
    status, patched = request(
        "PATCH",
        f"/betaAppReviewDetails/{detail_id}",
        {
            "data": {
                "type": "betaAppReviewDetails",
                "id": detail_id,
                "attributes": {
                    "contactFirstName": "Nour",
                    "contactLastName": "Gad",
                    "contactPhone": "+201111200148",
                    "contactEmail": "nour0gad@gmail.com",
                    "demoAccountRequired": False,
                    "notes": (
                        "Qetaatak can be browsed without an account. Sign-in is only needed "
                        "for account features such as chat and in-app voice calls. "
                        "This beta is for testing offers, coupons, price comparison, search, "
                        "and in-app voice calls before the App Store launch."
                    ),
                },
            }
        },
    )
    print("BETA_REVIEW_DETAIL_PATCH", status)
    if status not in (200, 201, 204):
        print(json.dumps(patched, ensure_ascii=False, indent=2)[:3000])

    # External testing needs Beta App Review for the first build. Submit if Apple allows;
    # report the exact API result instead of pretending the invite is usable before review.
    status, review = request(
        "POST",
        "/betaAppReviewSubmissions",
        {
            "data": {
                "type": "betaAppReviewSubmissions",
                "relationships": {
                    "build": {"data": {"type": "builds", "id": build["id"]}}
                },
            }
        },
        ok_statuses=(200, 201, 204, 409, 422),
    )
    print("BETA_REVIEW_SUBMIT_STATUS", status)
    print(json.dumps(review, ensure_ascii=False, indent=2)[:4000])
    print("INVITE_FLOW complete; tester email:", TESTER_EMAIL)
    return 0


if __name__ == "__main__":
    sys.exit(main())
