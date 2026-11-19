// قطعتك / Qetaatak — search online stores (Supabase Edge Function, Deno)
//
// Called by the app:  POST { "q": "iphone 15", "category_id": 12? }
// Returns:            { "products": [...], "live": true|false }
//
// Sources:
//   1. Products already in external_products (affiliate feeds you import, or earlier searches)
//   2. Google Shopping results through SerpApi, when SERPAPI_KEY is set.
//      Every search is cached for CACHE_HOURS and there is a DAILY_LIMIT, so the
//      free SerpApi plan (250 searches/month) isn't used up.
//
// Secrets (Edge Functions → Secrets):
//   SERPAPI_KEY   (optional — without it only imported products are returned)
//   DAILY_LIMIT   (optional, default 8 new outside searches per day)
//   CACHE_HOURS   (optional, default 72)
// Deploy with "Verify JWT" OFF (the app calls it with the publishable key).

import { createClient } from "npm:@supabase/supabase-js@2";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);
const SERPAPI_KEY = Deno.env.get("SERPAPI_KEY") ?? "";
const DAILY_LIMIT = Number(Deno.env.get("DAILY_LIMIT") ?? "20");
const CACHE_HOURS = Number(Deno.env.get("CACHE_HOURS") ?? "72");

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const normalise = (q: string) => q.trim().toLowerCase().replace(/\s+/g, " ").slice(0, 80);

type Product = {
  provider: string;
  source: string;
  title: string;
  price: number | null;
  currency: string;
  image_url: string | null;
  product_url: string;
  rating: number | null;
  reviews_count: number | null;
  category_id: number | null;
  query: string | null;
};

const SELECT = "id, provider, source, title, price, currency, image_url, product_url, rating, reviews_count, category_id";

async function fromDatabase(q: string, categoryId: number | null, browse: boolean) {
  const safe = q.replace(/[,()%*\\"]/g, " ");
  const text = `query.eq."${safe}",title.ilike."%${safe}%"`;
  let req = supabase.from("external_products").select(SELECT).order("updated_at", { ascending: false }).limit(60);
  if (categoryId) {
    const { data: ids } = await supabase.rpc("category_subtree", { p_id: categoryId });
    const branch = `category_id.in.(${(ids ?? [categoryId]).join(",")})`;
    // Browsing a category: anything found for it before, or matching its name.
    // Searching inside a category: must match the text.
    req = browse ? req.or(`${text},${branch}`) : req.or(text);
  } else {
    req = req.or(text);
  }
  const { data, error } = await req;
  if (error) throw error;
  return (data ?? []).map((p) => ({ ...p, product_url: withAffiliate(p.product_url) }));
}

/**
 * Adds your affiliate code to store links, also for products saved earlier.
 *   AMAZON_TAG       → ?tag=... on amazon links
 *   AFFILIATE_RULES  → JSON per store domain, e.g.
 *     {"noon.com": {"param": "utm_source", "value": "qetaatak"},
 *      "jumia.com.eg": {"wrap": "https://track.example.com/?url={url}"}}
 * Links that go through google.com/goto can't be changed (the store address is hidden).
 */
function withAffiliate(link: string): string {
  let u: URL;
  try {
    u = new URL(link);
  } catch {
    return link;
  }
  const host = u.hostname.replace(/^www\./, "");
  const tag = Deno.env.get("AMAZON_TAG")?.trim();
  if (tag && /(^|\.)amazon\./.test(host) && !u.searchParams.get("tag")) {
    u.searchParams.set("tag", tag);
    return u.toString();
  }
  let rules: Record<string, { param?: string; value?: string; wrap?: string }> = {};
  try {
    rules = JSON.parse(Deno.env.get("AFFILIATE_RULES") ?? "{}");
  } catch {
    return link;
  }
  for (const [domain, rule] of Object.entries(rules)) {
    if (host !== domain && !host.endsWith("." + domain)) continue;
    if (rule.wrap) return rule.wrap.replace("{url}", encodeURIComponent(link));
    if (rule.param && rule.value) {
      u.searchParams.set(rule.param, rule.value);
      return u.toString();
    }
  }
  return link;
}

let lastSerpInfo: Record<string, unknown> = {};

async function serp(params: Record<string, string>) {
  const url = new URL("https://serpapi.com/search.json");
  for (const [k, v] of Object.entries(params)) url.searchParams.set(k, v);
  url.searchParams.set("api_key", SERPAPI_KEY);
  const res = await fetch(url);
  const json = await res.json().catch(() => ({}));
  lastSerpInfo[params.engine] = { status: res.status, error: json.error };
  if (!res.ok || json.error) {
    console.error("SerpApi error", params.engine, res.status, json.error);
    return null;
  }
  return json;
}

const num = (v: unknown) => (typeof v === "number" ? v : null);

/** Amazon Egypt: prices in EGP with star ratings. */
async function fromAmazon(q: string, categoryId: number | null): Promise<Product[]> {
  const json = await serp({ engine: "amazon", k: q, amazon_domain: Deno.env.get("AMAZON_DOMAIN") ?? "amazon.eg" });
  if (!json) return [];
  const tag = Deno.env.get("AMAZON_TAG")?.trim(); // affiliate tag
  return ((json.organic_results ?? []) as Record<string, unknown>[])
    .map((r): Product | null => {
      let link = (r.link_clean ?? r.link) as string | undefined;
      if (!link || !r.title) return null;
      if (tag) {
        const u = new URL(link);
        u.searchParams.set("tag", tag);
        link = u.toString();
      }
      return {
        provider: "serpapi", source: "Amazon.eg", title: String(r.title),
        price: num(r.extracted_price), currency: "EGP", image_url: (r.thumbnail as string) ?? null,
        product_url: link, rating: num(r.rating), reviews_count: num(r.reviews),
        category_id: categoryId, query: normalise(q),
      };
    })
    .filter((p): p is Product => p !== null)
    .slice(0, 20);
}

// Egyptian stores and classifieds looked up through Google (web results, Egypt).
const SITES: Record<string, string> = {
  "noon.com": "noon",
  "jumia.com.eg": "Jumia",
  "dubizzle.com.eg": "Dubizzle (OLX)",
  "olx.com.eg": "OLX",
  "btech.com": "B.TECH",
  "2b.com.eg": "2B",
  "raneen.com": "Raneen",
  "carrefouregypt.com": "Carrefour",
};

function siteName(link: string): string | null {
  let host: string;
  try {
    host = new URL(link).hostname.replace(/^www\./, "");
  } catch {
    return null;
  }
  for (const [domain, name] of Object.entries(SITES)) {
    if (host === domain || host.endsWith("." + domain)) return name;
  }
  return null;
}

/** Finds an EGP price like "EGP 12,999", "12.999 جنيه" or "١٢٬٩٩٩ ج.م" in a text. */
function findPrice(text: string): number | null {
  const t = text.replace(/[٠-٩]/g, (d) => String("٠١٢٣٤٥٦٧٨٩".indexOf(d))).replace(/٬/g, ",");
  const m = t.match(/(?:EGP|E£|ج\.?\s?م|جنيه)\s*([\d][\d,.]*)/i) ?? t.match(/([\d][\d,.]*)\s*(?:EGP|E£|ج\.?\s?م|جنيه)/i);
  if (!m) return null;
  const n = Number(m[1].replace(/,/g, "").replace(/\.(?=\d{3}\b)/g, ""));
  return Number.isFinite(n) && n > 0 ? n : null;
}

/** Google sometimes returns its own redirect URLs (google.com/url?q=...): unwrap them. */
function realLink(r: Record<string, unknown>): string | undefined {
  const raw = (r.link ?? r.redirect_link) as string | undefined;
  if (!raw) return undefined;
  try {
    const u = new URL(raw);
    if (u.hostname.endsWith("google.com")) {
      const inner = u.searchParams.get("url") ?? u.searchParams.get("adurl") ?? u.searchParams.get("q");
      return inner && /^https?:\/\//.test(inner) ? inner : undefined;
    }
    return raw;
  } catch {
    return undefined;
  }
}

/** One Google search limited to one store (Google ignores "site:a OR site:b"). */
async function fromGoogleSite(q: string, site: string, categoryId: number | null): Promise<Product[]> {
  const json = await serp({ engine: "google", q: `${q} site:${site}`, gl: "eg", hl: "en", google_domain: "google.com.eg" });
  if (!json) return [];
  const organic = (json.organic_results ?? []) as Record<string, unknown>[];
  (lastSerpInfo.google ??= {} as Record<string, unknown>);
  (lastSerpInfo.google as Record<string, unknown>)[site] = organic.slice(0, 3).map((r) => String(r.displayed_link ?? ""));
  return organic
    .map((r): Product | null => {
      // Google may hide the target behind a google.com/goto link: it still opens the
      // store page, and the store is read from the displayed address.
      const link = realLink(r) ?? (r.link as string | undefined);
      if (!link || !r.title) return null;
      const shown = String(r.displayed_link ?? "").split(" ")[0];
      const source = siteName(link) ?? (shown ? siteName(shown.startsWith("http") ? shown : `https://${shown}`) : null);
      if (!source) return null;
      // deno-lint-ignore no-explicit-any
      const rich = (r as any).rich_snippet ?? {};
      const ext = rich.top?.detected_extensions ?? rich.bottom?.detected_extensions ?? {};
      const price = num(ext.price) ?? findPrice(`${r.title} ${r.snippet ?? ""} ${JSON.stringify(rich)}`);
      const title = String(r.title).replace(/\s*[|\-–]\s*(noon|Jumia|dubizzle|OLX|B\.?TECH|2B).*$/i, "");
      return {
        provider: "serpapi", source, title,
        price, currency: "EGP", image_url: (r.thumbnail as string) ?? null,
        product_url: link, rating: num(ext.rating), reviews_count: num(ext.reviews),
        category_id: categoryId, query: normalise(q),
      };
    })
    .filter((p): p is Product => p !== null);
}

/** Google results from Egyptian stores (GOOGLE_SITES, default noon + Dubizzle (OLX); each site = 1 search). */
async function fromGoogle(q: string, categoryId: number | null): Promise<Product[]> {
  const sites = (Deno.env.get("GOOGLE_SITES") ?? "noon.com,dubizzle.com.eg").split(",").map((d) => d.trim()).filter(Boolean);
  const lists = await Promise.all(sites.map((site) => fromGoogleSite(q, site, categoryId)));
  return lists.flat();
}

/** Searches every enabled source at once (SERPAPI_SOURCES, default "amazon,google"). */
async function fromSerpApi(q: string, categoryId: number | null): Promise<Product[]> {
  const sources = (Deno.env.get("SERPAPI_SOURCES") ?? "amazon,google").split(",").map((s) => s.trim());
  lastSerpInfo = { sources };
  const lists = await Promise.all([
    sources.includes("amazon") ? fromAmazon(q, categoryId) : Promise.resolve([]),
    sources.includes("google") ? fromGoogle(q, categoryId) : Promise.resolve([]),
  ]);
  const all = lists.flat();
  lastSerpInfo.count = all.length;
  return all;
}

/** "ok" = call the outside API; "cached" = fresh results already saved; "limit" = daily cap reached. */
async function canUseOutsideApi(q: string, cacheHours: number): Promise<"ok" | "cached" | "limit" | "off"> {
  if (!SERPAPI_KEY) return "off";
  const { data: cached } = await supabase.from("external_search_cache")
    .select("fetched_at").eq("query", q).maybeSingle();
  if (cached && Date.now() - new Date(cached.fetched_at).getTime() < cacheHours * 3600_000) {
    return "cached"; // fresh enough
  }
  const since = new Date(Date.now() - 24 * 3600_000).toISOString();
  const { count } = await supabase.from("external_search_cache")
    .select("query", { count: "exact", head: true }).gte("fetched_at", since);
  return (count ?? 0) < DAILY_LIMIT ? "ok" : "limit";
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const body = await req.json().catch(() => ({}));
    const q = normalise(String(body.q ?? ""));
    const categoryId = body.category_id ? Number(body.category_id) : null;
    // Category pages search the category's name: results stay valid for a month.
    const browse = body.kind === "category";
    const cacheHours = browse ? 720 : CACHE_HOURS;
    if (q.length < 2) return Response.json({ products: [], live: false }, { headers: cors });

    // live=false → only return saved results (costs nothing). The app asks for a live
    // search only when the user taps "search online stores".
    const wantLive = body.live !== false;
    let live = false;
    const allowed = wantLive ? await canUseOutsideApi(q, cacheHours) : "cached";
    if (allowed === "ok") {
      const found = await fromSerpApi(q, categoryId);
      if (found.length) {
        const { error } = await supabase.from("external_products")
          .upsert(found.map((p) => ({ ...p, updated_at: new Date().toISOString() })),
            { onConflict: "provider,product_url" });
        if (error) {
          console.error("upsert failed", error);
          lastSerpInfo.upsert_error = error.message;
        }
        // Only remember searches that found something, so empty ones can be retried.
        await supabase.from("external_search_cache")
          .upsert({ query: q, fetched_at: new Date().toISOString(), results: found.length });
      }
      live = true;
    }

    const products = await fromDatabase(q, categoryId, browse);
    const out = { products, live, limited: allowed === "limit" };
    return Response.json(body.debug ? { ...out, serp: lastSerpInfo } : out, { headers: cors });
  } catch (e) {
    console.error(e);
    return Response.json({ products: [], error: String(e) }, { status: 500, headers: cors });
  }
});
