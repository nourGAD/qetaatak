// Coupons from affiliate networks (free to join; the network pays a commission on each sale).
// Admitad: set ADMITAD_CLIENT_ID, ADMITAD_CLIENT_SECRET and ADMITAD_WEBSITE_ID (your ad space id) as
// Edge Function secrets. Nothing runs until they exist.
import { safeExternalUrl } from "./search_rules.ts";

type Row = {
  external_id: string; store: string; title: string; code: string | null; url: string;
  expires_at: string | null; region: string | null; image_url: string | null;
};

// deno-lint-ignore no-explicit-any
export function admitadRow(c: any): Row | null {
  if (!c || c.id == null || typeof c.goto_link !== "string" || !safeExternalUrl(c.goto_link) ||
      !c.goto_link.startsWith("https://")) return null;
  const store = String(c.campaign?.name ?? "").trim();
  let title = String(c.name ?? "").trim();
  const discount = String(c.discount ?? "").trim();
  if (discount && !title.includes(discount)) title = `${discount} – ${title}`;
  const rawCode = String(c.promocode ?? "").trim();
  const code = !rawCode || /^not\s*required$/i.test(rawCode) || /^NOT REQUIRED$/i.test(rawCode) ? null : rawCode;
  const end = c.date_end ? Date.parse(String(c.date_end).replace(" ", "T")) : NaN;
  if (Number.isFinite(end) && end < Date.now()) return null;
  const regions = Array.isArray(c.regions) ? c.regions.map((r: unknown) => String(r).toUpperCase()).filter((r: string) => /^[A-Z]{2}$/.test(r)) : [];
  if (!store || title.length < 3) return null;
  return {
    external_id: String(c.id), store: store.slice(0, 80), title: title.slice(0, 200), code,
    url: c.goto_link, expires_at: Number.isFinite(end) ? new Date(end).toISOString() : null,
    region: confirmedCouponRegion(regions, String(c.name ?? "")),
    image_url: typeof c.image === "string" && c.image.startsWith("https://") ? c.image : null,
  };
}

// deno-lint-ignore no-explicit-any
export async function refreshAdmitadCoupons(db: any) {
  const id = Deno.env.get("ADMITAD_CLIENT_ID"), secret = Deno.env.get("ADMITAD_CLIENT_SECRET");
  const site = Deno.env.get("ADMITAD_WEBSITE_ID");
  if (!id || !secret || !site) return { admitad: "not configured" };
  const tokenRes = await fetch("https://api.admitad.com/token/", {
    method: "POST",
    headers: { Authorization: "Basic " + btoa(`${id}:${secret}`), "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "client_credentials", client_id: id, scope: "coupons coupons_for_website websites advcampaigns_for_website" }),
    signal: AbortSignal.timeout(10000),
  });
  if (!tokenRes.ok) return { admitad: `token ${tokenRes.status}` };
  const token = (await tokenRes.json())?.access_token;
  if (!token) return { admitad: "no token" };
  const rows: Row[] = [];
  let complete = false;
  const seen = new Set<string>();
  for (let offset = 0; offset < 1000; offset += 200) {
    const r = await fetch(`https://api.admitad.com/coupons/website/${encodeURIComponent(site)}/?limit=200&offset=${offset}`, {
      headers: { Authorization: `Bearer ${token}` }, signal: AbortSignal.timeout(15000),
    });
    if (!r.ok) {
      // Usually a wrong ADMITAD_WEBSITE_ID: report which ad spaces this account really has (ids and status only).
      let spaces = "";
      try {
        const w = await fetch("https://api.admitad.com/websites/v2/?limit=20", {
          headers: { Authorization: `Bearer ${token}` }, signal: AbortSignal.timeout(10000),
        });
        // deno-lint-ignore no-explicit-any
        const list = ((await w.json())?.results ?? []) as any[];
        spaces = list.map((x) => `${x.id}:${x.status}`).join(",") || `websites ${w.status}`;
      } catch (_) { /* ignore */ }
      return { admitad: `coupons ${r.status}`, set_id_length: String(site).length, ad_spaces: spaces };
    }
    const json = await r.json();
    // deno-lint-ignore no-explicit-any
    if (!Array.isArray(json?.results)) return { admitad: "unexpected response; previous offers retained" };
    const items = json.results as any[];
    for (const c of items) {
      const row = admitadRow(c);
      if (row && !seen.has(row.external_id)) { seen.add(row.external_id); rows.push(row); }
    }
    if (items.length < 200) { complete = true; break; }
  }
  if (!complete) return { admitad: "page limit reached; previous offers retained" };
  const { data, error } = await db.rpc("replace_source_coupons", { p_source: "admitad", p_rows: rows });
  if (error) return { admitad: "save failed: " + error.message };
  return { admitad: "ok", coupons: rows.length, saved: data, programs: await admitadPrograms(token, site) };
}

/** Which programs we joined (names and status only), for the health report. */
async function admitadPrograms(token: string, site: string) {
  try {
    const r = await fetch(`https://api.admitad.com/advcampaigns/website/${encodeURIComponent(site)}/?limit=500`, {
      headers: { Authorization: `Bearer ${token}` }, signal: AbortSignal.timeout(15000),
    });
    if (!r.ok) return `programs ${r.status}`;
    // deno-lint-ignore no-explicit-any
    const list = ((await r.json())?.results ?? []) as any[];
    const by: Record<string, string[]> = {};
    for (const c of list) {
      const st = String(c?.connection_status ?? "unknown");
      (by[st] ??= []).push(String(c?.name ?? c?.id).slice(0, 40));
    }
    return Object.fromEntries(Object.entries(by).map(([k, v]) => [k, { n: v.length, names: v.slice(0, 60) }]));
  } catch (_) { return "programs error"; }
}

/** Worldwide programs often carry country-only codes ("US New User Code", "UK only"):
 * keep those for that country instead of showing them in Egypt. */
const TITLE_COUNTRIES: [RegExp, string][] = [
  [/\b(?:US|USA)\b|\b[Uu]nited [Ss]tates\b/, "US"], [/\b(UK|United Kingdom)\b/i, "GB"],
  [/\b(KSA|Saudi)\b/i, "SA"], [/\b(UAE|Emirates)\b/i, "AE"], [/\b(EU|Europe)\b/i, "DE,FR,IT,ES,NL"],
  [/\b(Canada|CA)\b/, "CA"], [/\b(Australia|AU)\b/, "AU"], [/\b(Brazil|BR)\b/, "BR"],
];
export function titleRegion(text: string): string | null {
  const hit = TITLE_COUNTRIES.filter(([re]) => re.test(text)).map(([, r]) => r);
  if (/\b(egypt|EG)\b|مصر/i.test(text)) hit.push("EG");
  if (/\b(?:Russia|RUB)\b|руб\.?|₽|Россия/i.test(text)) hit.push("RU");
  return hit.length ? hit.join(",") : null;
}

/** Title hints may narrow explicit network regions, but cannot confer eligibility. */
export function confirmedCouponRegion(regions: string[], title: string): string | null {
  const explicit = [...new Set(regions.filter((r) => /^[A-Z]{2}$/.test(r) && !["WW", "EU", "XX"].includes(r)))];
  const hint = titleRegion(title);
  const confirmed = hint ? explicit.filter((r) => hint.split(",").includes(r)) : explicit;
  return confirmed.length ? confirmed.join(",") : null;
}
