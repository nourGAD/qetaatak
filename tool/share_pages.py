#!/usr/bin/env python3
"""Writes build/web/l/<id>.html for every live ad: a copy of the app page with the ad's own
title, price and photo in the link-preview tags, so WhatsApp/Facebook show them.
(firebase.json has cleanUrls, so /l/<id> serves l/<id>.html; other ids fall back to the app.)"""
import html, json, os, re, sys, urllib.request

WEB = sys.argv[1] if len(sys.argv) > 1 else "build/web"
URL = os.environ.get("SUPABASE_URL", "https://bzwowgnodhctdygdbrip.supabase.co")
KEY = os.environ.get("SUPABASE_KEY", "sb_publishable_5LjZ39HVVf6Ovwd50PIkEg_2vZRV5Vt")
SITE = "https://qatatak.web.app"

req = urllib.request.Request(
    f"{URL}/rest/v1/listings?select=id,title,price,description,listing_images(url,sort_order)"
    "&status=in.(active,reserved)&order=id.desc&limit=3000",
    headers={"apikey": KEY, "Authorization": f"Bearer {KEY}"})
ads = json.load(urllib.request.urlopen(req, timeout=60))
page = open(os.path.join(WEB, "index.html"), encoding="utf-8").read()

def meta(prop, value):
    return f'<meta property="{prop}" content="{html.escape(value, quote=True)}">'

os.makedirs(os.path.join(WEB, "l"), exist_ok=True)
for ad in ads:
    imgs = sorted(ad.get("listing_images") or [], key=lambda i: i.get("sort_order") or 0)
    price = ad.get("price") or 0
    title = ad["title"].strip()
    desc = (f"{price:,.0f} ج.م · " if price > 0 else "") + re.sub(r"\s+", " ", (ad.get("description") or "")).strip()[:150]
    tags = "\n".join([
        meta("og:title", f"{title} | قطعتك"),
        meta("og:description", desc or "إعلان على قطعتك"),
        meta("og:image", imgs[0]["url"] if imgs else f"{SITE}/og.png"),
        meta("og:url", f"{SITE}/l/{ad['id']}"),
        meta("og:type", "product"),
    ])
    out = re.sub(r'\s*<meta property="og:(title|description|image|type)"[^>]*>', "", page)
    out = re.sub(r"<title>[^<]*</title>", f"<title>{html.escape(title)} | قطعتك</title>", out, count=1)
    out = out.replace("</head>", tags + "\n</head>", 1)
    with open(os.path.join(WEB, "l", f"{ad['id']}.html"), "w", encoding="utf-8") as f:
        f.write(out)
print(f"share pages: {len(ads)}")
