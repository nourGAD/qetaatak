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
  let req = supabase.from("external_products").select(SELECT).limit(40);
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
  return data ?? [];
}

let lastSerpInfo: Record<string, unknown> = {};

/**
 * Products through SerpApi. Google Shopping doesn't support Egypt, so the
 * default is Amazon Egypt (amazon.eg): prices in EGP with star ratings.
 * SERPAPI_ENGINE=google_shopping + SERPAPI_GL=<country> switches to Google Shopping elsewhere.
 */
async function fromSerpApi(q: string, categoryId: number | null): Promise<Product[]> {
  const engine = Deno.env.get("SERPAPI_ENGINE") ?? "amazon";
  const url = new URL("https://serpapi.com/search.json");
  url.searchParams.set("engine", engine);
  url.searchParams.set("api_key", SERPAPI_KEY);
  if (engine === "amazon") {
    url.searchParams.set("k", q);
    url.searchParams.set("amazon_domain", Deno.env.get("AMAZON_DOMAIN") ?? "amazon.eg");
  } else {
    url.searchParams.set("q", q);
    url.searchParams.set("gl", Deno.env.get("SERPAPI_GL") ?? "ae");
    url.searchParams.set("hl", Deno.env.get("SERPAPI_HL") ?? "en");
  }
  const res = await fetch(url);
  const json = await res.json().catch(() => ({}));
  lastSerpInfo = { engine, status: res.status, error: json.error, keys: Object.keys(json) };
  if (!res.ok || json.error) {
    console.error("SerpApi error", res.status, json.error);
    return [];
  }
  const items = [
    ...(json.organic_results ?? []),
    ...(json.shopping_results ?? []),
    ...(json.inline_shopping_results ?? []),
    ...((json.categorized_shopping_results ?? []) as { shopping_results?: unknown[] }[])
      .flatMap((c) => c.shopping_results ?? []),
  ] as Record<string, unknown>[];
  lastSerpInfo.count = items.length;
  const store = engine === "amazon" ? "Amazon.eg" : null;
  // Optional affiliate tag (Amazon Associates), added to every Amazon link.
  const tag = Deno.env.get("AMAZON_TAG");
  return items
    .map((r): Product | null => {
      let link = (r.link_clean ?? r.link ?? r.product_link) as string | undefined;
      if (!link || !r.title) return null;
      if (tag && engine === "amazon") {
        const u = new URL(link);
        u.searchParams.set("tag", tag);
        link = u.toString();
      }
      return {
        provider: "serpapi",
        source: store ?? String(r.source ?? "Store"),
        title: String(r.title),
        price: typeof r.extracted_price === "number" ? r.extracted_price : null,
        currency: "EGP",
        image_url: (r.thumbnail as string) ?? null,
        product_url: link,
        rating: typeof r.rating === "number" ? r.rating : null,
        reviews_count: typeof r.reviews === "number" ? r.reviews : null,
        category_id: categoryId,
        query: normalise(q),
      };
    })
    .filter((p): p is Product => p !== null)
    .slice(0, 30);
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
