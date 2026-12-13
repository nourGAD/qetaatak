// Free, opt-in merchant feeds only. No search API or scraping is used.
import { safeExternalUrl } from "./search_rules.ts";

type Feed = { id: string; source: string; url: string; merchantDomains: string[] };
const MAX_ROWS = 20;
const MAX_FEEDS = 4;
const MAX_BYTES = 512 * 1024;
const TTL = 24 * 3600_000;

export function approvedUrl(raw: unknown, domains: string[]): string | null {
  if (typeof raw !== "string" || !safeExternalUrl(raw)) return null;
  try {
    const u = new URL(raw);
    if (u.protocol !== "https:" || u.username || u.password || u.port ||
        !domains.some(d => u.hostname === d || u.hostname.endsWith("." + d))) return null;
    u.hash = "";
    return u.toString();
  } catch { return null; }
}

export function parseFeeds(raw: string): Feed[] {
  try {
    const rows = JSON.parse(raw);
    if (!Array.isArray(rows)) return [];
    const seen = new Set<string>();
    return rows.filter((f): f is Feed => {
      if (!f || typeof f.id !== "string" || !/^[a-z0-9_-]{1,32}$/.test(f.id) ||
          seen.has(f.id) || typeof f.source !== "string" || !f.source.trim() ||
          !Array.isArray(f.merchantDomains) || !f.merchantDomains.length ||
          !f.merchantDomains.every((d: unknown) => typeof d === "string" &&
            /^(?:[a-z0-9-]+\.)+[a-z]{2,}$/.test(d)) ||
          typeof f.url !== "string" || !safeExternalUrl(f.url)) return false;
      const u = new URL(f.url);
      if (u.protocol !== "https:" || u.username || u.password || u.port) return false;
      seen.add(f.id);
      return true;
    }).slice(0, MAX_FEEDS);
  } catch { return []; }
}

export function normalizeOffer(raw: unknown, feed: Feed, now: number) {
  if (!raw || typeof raw !== "object") return null;
  const r = raw as Record<string, unknown>;
  const title = typeof r.title === "string" ? r.title.trim().slice(0, 180) : "";
  const product_url = approvedUrl(r.product_url, feed.merchantDomains);
  const price = typeof r.price === "number" ? r.price : NaN;
  const original_price = typeof r.original_price === "number" ? r.original_price : NaN;
  const currency = typeof r.currency === "string" ? r.currency.toUpperCase() : "";
  const expiry = typeof r.expires_at === "string" ? Date.parse(r.expires_at) : NaN;
  if (title.length < 4 || !product_url || !Number.isFinite(price) || price <= 0 ||
      !Number.isFinite(original_price) || original_price <= price || original_price > 9999999999 ||
      !/^(EGP|SAR|AED|USD|EUR)$/.test(currency) || !Number.isFinite(expiry) || expiry <= now ||
      r.in_stock === false) return null;
  const rounded = Math.round(price * 100) / 100;
  const old = Math.round(original_price * 100) / 100;
  if (old <= rounded || rounded <= 0) return null;
  return { provider: "auto-deals:" + feed.id, source: feed.source.slice(0, 80), title,
    product_url, price: rounded, original_price: old, currency,
    image_url: typeof r.image_url === "string" && safeExternalUrl(r.image_url) &&
      r.image_url.startsWith("https://") ? r.image_url : null,
    category_id: null, query: "deals:auto", expires_at: new Date(expiry).toISOString(),
    verified_until: new Date(Math.min(expiry, now + TTL)).toISOString(),
    updated_at: new Date(now).toISOString() };
}

async function readFeed(url: string): Promise<unknown[]> {
  const response = await fetch(url, { redirect: "error", signal: AbortSignal.timeout(8000),
    headers: { accept: "application/json" } });
  if (!response.ok || !response.body || !response.headers.get("content-type")?.includes("json")) {
    await response.body?.cancel();
    throw new Error("feed unavailable");
  }
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let bytes = 0, text = "";
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      bytes += value.length;
      if (bytes > MAX_BYTES) throw new Error("feed exceeds size limit");
      text += decoder.decode(value, { stream: true });
    }
    text += decoder.decode();
  } finally { await reader.cancel(); }
  const data = JSON.parse(text);
  if (!Array.isArray(data)) throw new Error("invalid feed");
  return data.slice(0, MAX_ROWS);
}

async function linkValid(url: string): Promise<boolean> {
  try {
    // No redirects: never send a request to an unapproved target.
    const r = await fetch(url, { method: "HEAD", redirect: "manual", signal: AbortSignal.timeout(3500) });
    await r.body?.cancel();
    return r.ok;
  } catch { return false; }
}

// deno-lint-ignore no-explicit-any
export async function refreshAutoDeals(db: any, config: string) {
  const feeds = parseFeeds(config);
  const result: Record<string, { accepted: number; rejected: number; status: string }> = {};
  const configured = feeds.map(f => f.id);
  const { error: syncError } = await db.rpc("sync_auto_deal_sources", { p_ids: configured });
  if (syncError) throw new Error("source sync failed");
  for (const feed of feeds) {
    const now = Date.now();
    const { error: seedError } = await db.from("auto_deal_sources").upsert(
      { id: feed.id, name: feed.source.slice(0, 80), configured: true }, { onConflict: "id" });
    if (seedError) throw new Error("source registration failed");
    const { data, error } = await db.from("auto_deal_sources").select("enabled").eq("id", feed.id).single();
    if (error || !data) throw new Error("source settings failed");
    if (!data.enabled) { result[feed.id] = { accepted: 0, rejected: 0, status: "disabled" }; continue; }
    let accepted = 0, rejected = 0, status = "ok";
    try {
      const raw = await readFeed(feed.url);
      const offers = new Map<string, NonNullable<ReturnType<typeof normalizeOffer>>>();
      for (const item of raw) {
        const normalized = normalizeOffer(item, feed, now);
        if (!normalized || offers.has(normalized.product_url)) { rejected++; continue; }
        offers.set(normalized.product_url, normalized);
      }
      const valid = [];
      const rows = [...offers.values()];
      // Small batches bound connections and runtime.
      for (let i = 0; i < rows.length; i += 5) {
        const checks = await Promise.all(rows.slice(i, i + 5).map(async o => ({ o, valid: await linkValid(o.product_url) })));
        for (const c of checks) { if (c.valid) valid.push(c.o); else rejected++; }
      }
      const { error: writeError } = await db.rpc("replace_auto_deals", { p_source: feed.id, p_offers: valid });
      if (writeError) throw new Error("offer write failed");
      accepted = valid.length;
    } catch { status = "error"; }
    const { error: logError } = await db.from("auto_deal_sources").update({
      last_run: new Date(now).toISOString(), last_status: status, accepted, rejected
    }).eq("id", feed.id);
    if (logError) throw new Error("source status failed");
    result[feed.id] = { accepted, rejected, status };
  }
  return { configured: feeds.length, sources: result };
}
