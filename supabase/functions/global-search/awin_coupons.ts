// Official Awin publisher Offers API. An unconfigured integration is a no-op.
// Only joined programmes and active, public, country-qualified offers are imported.
import { safeExternalUrl } from "./search_rules.ts";
type Row = { external_id: string; store: string; title: string; code: string | null;
  url: string; expires_at: string | null; region: string | null; image_url: null };
type Json = Record<string, unknown>;
const object = (v: unknown): Json => v && typeof v === "object" && !Array.isArray(v) ? v as Json : {};
const str = (v: unknown): string => typeof v === "string" ? v.trim() : "";
function utcDate(v: unknown): number {
  const s = str(v);
  if (!s) return NaN;
  return Date.parse(/(?:Z|[+-]\d\d:\d\d)$/i.test(s) ? s : s + "Z");
}
export function awinRow(raw: unknown, now = Date.now()): Row | null {
  const p = object(raw), advertiser = object(p.advertiser), voucher = object(p.voucher), regions = object(p.regions);
  if (advertiser.joined !== true || !["voucher","promotion"].includes(str(p.type))) return null;
  if (!Number.isSafeInteger(p.promotionId) || Number(p.promotionId) <= 0) return null;
  const store = str(advertiser.name), title = str(p.title);
  const terms = str(p.terms);
  const url = str(p.urlTracking);
  const code = str(voucher.code);
  if (!store || !title || !safeExternalUrl(url) || (p.type === "voucher" && !code)) return null;
  const start = utcDate(p.startDate), end = utcDate(p.endDate);
  if ((p.startDate && !Number.isFinite(start)) || (p.endDate && !Number.isFinite(end))) return null;
  if ((Number.isFinite(start) && start > now) || (Number.isFinite(end) && end <= now)) return null;
  const countries = Array.isArray(regions.list) ? regions.list.map((x) => str(object(x).countryCode).toUpperCase()).filter((c) => /^[A-Z]{2}$/.test(c)) : [];
  if (regions.all !== true && countries.length === 0) return null;
  // Skip notes meant for publishers (commission terms) and codes that aren't codes ("50% Discount").
  if (/commission/i.test(title) || (code && !/^[A-Z0-9_-]{3,30}$/i.test(code))) return null;
  // Drop empty-ish terms ("N/A", "no", "applies to all commission groups").
  const cleanTerms = /^(n\/?a|no|none|-|applies to all commission groups\.?)$/i.test(terms.trim()) || /commission/i.test(terms) ? "" : terms;
  return { external_id: String(p.promotionId), store: store.replace(/\s*affiliate program\s*$/i, "").slice(0,80),
    title: (title + (cleanTerms ? " — " + cleanTerms : "")).slice(0,200), code: code.slice(0,60) || null,
    url, expires_at: Number.isFinite(end) ? new Date(end).toISOString() : null,
    region: regions.all === true ? null : [...new Set(countries)].join(","), image_url: null };
}

// The response shape can differ by publisher API version. Never deactivate old offers on
// a malformed, repeated, or truncated response. Replace only after all pages are received.
export function awinPage(raw: unknown): unknown[] | null {
  if (Array.isArray(raw)) return raw;
  const p = object(raw);
  for (const k of ["promotions", "data", "offers"]) if (Array.isArray(p[k])) return p[k] as unknown[];
  return null;
}
type CouponDb = { rpc(name: string, params: Record<string, unknown>): PromiseLike<{data: unknown; error: unknown}> };
export async function refreshAwinCoupons(db: CouponDb) {
  const publisher = Deno.env.get("AWIN_PUBLISHER_ID") ?? "";
  const token = Deno.env.get("AWIN_ACCESS_TOKEN") ?? "";
  if (!/^\d+$/.test(publisher) || !token) return { awin: "not configured" };
  const rows = new Map<string, Row>();
  const seen = new Set<string>();
  const pageSize = 200;
  let complete = false;
  for (let page = 1; page <= 10; page++) {
    const response = await fetch(`https://api.awin.com/publisher/${publisher}/promotions`, {
      method: "POST", headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: JSON.stringify({ filters: { membership: "joined", status: "active", type: "all" },
        pagination: { page, pageSize } }),
      signal: AbortSignal.timeout(12000),
    });
    if (!response.ok) return { awin: `http ${response.status}` };
    const items = awinPage(await response.json());
    if (!items || items.length > pageSize) return { awin: "unexpected response" };
    for (const item of items) {
      const id = object(item).promotionId;
      if (!Number.isSafeInteger(id) || seen.has(String(id))) return { awin: "incomplete response" };
      seen.add(String(id));
      const row = awinRow(item);
      if (row) rows.set(row.external_id, row);
    }
    if (items.length < pageSize) { complete = true; break; }
  }
  if (!complete) return { awin: "page limit reached; previous offers retained" };
  // A parser mismatch must not wipe the last successful import.
  if (seen.size && !rows.size) return { awin: "no eligible rows; previous offers retained" };
  const { data, error } = await db.rpc("replace_source_coupons", { p_source: "awin", p_rows: [...rows.values()] });
  return error ? { awin: "save failed" } : { awin: "ok", awin_coupons: rows.size, awin_saved: data };
}
