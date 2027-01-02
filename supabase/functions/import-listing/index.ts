// قطعتك — "Move your ad here": read an ad from another site (link) or from a screenshot and return a
// ready listing draft (title, description, price, photos copied to our storage). The seller checks and posts.
// Link: the page's share data (Open Graph / schema.org) first; Gemini (free) reads the page text only when
// that's not enough. Screenshot: Gemini reads it. Gemini also picks the category from the title. Limit: user_limits.imports_per_day (default 10).
import { createClient } from "npm:@supabase/supabase-js@2";
import { withCors } from "../_shared/cors.ts";
import { geminiModels } from "../_shared/gemini.ts";
import { reportStatus } from "../_shared/status.ts";
import { safeFetch } from "../_shared/safe_fetch.ts";

const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const DEFAULT_LIMIT = 10;
const UA = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36";

type Draft = { title?: string; description?: string; price?: number; currency?: string; images: string[]; category?: number };

/** Categories an ad can be posted in ("id: Parent > Name"), for Gemini to pick from. */
async function leafCategories(): Promise<{ list: string; ids: Set<number> }> {
  const { data: cats } = await supabase.from("categories").select("id, parent_id, name_en");
  const parents = new Set((cats ?? []).map((c) => c.parent_id).filter((x) => x != null));
  const byId = new Map((cats ?? []).map((c) => [c.id, c]));
  const leaves = (cats ?? []).filter((c) => !parents.has(c.id));
  return {
    ids: new Set(leaves.map((c) => c.id as number)),
    list: leaves.map((c) => {
      const p = c.parent_id ? byId.get(c.parent_id) : null;
      return `${c.id}: ${p ? p.name_en + " > " : ""}${c.name_en}`;
    }).join("\n"),
  };
}

const json = (b: unknown, status = 200) => Response.json(b, { status, headers: cors });

function decode(s: string): string {
  return s.replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&#39;|&#x27;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
    .replace(/&#(\d+);/g, (_, n) => String.fromCharCode(Number(n))).replace(/\s+/g, " ").trim();
}

function meta(html: string, prop: string): string[] {
  const out: string[] = [];
  const re = new RegExp(`<meta[^>]+(?:property|name|itemprop)=["']${prop}["'][^>]*>`, "gi");
  for (const tag of html.match(re) ?? []) {
    const c = tag.match(/content=["']([^"']*)["']/i)?.[1];
    if (c) out.push(decode(c));
  }
  return out;
}

function toPrice(v: unknown): number | undefined {
  if (typeof v === "number" && v > 0) return v;
  const s = String(v ?? "").replace(/[٠-٩]/g, (d) => String("٠١٢٣٤٥٦٧٨٩".indexOf(d))).replace(/[^0-9.]/g, "");
  const n = Number(s);
  return Number.isFinite(n) && n > 0 && n < 1e10 ? n : undefined;
}

/** schema.org Product / Offer / Car / Accommodation in JSON-LD blocks. */
function fromJsonLd(html: string, d: Draft) {
  for (const m of html.matchAll(/<script[^>]+application\/ld\+json[^>]*>([\s\S]*?)<\/script>/gi)) {
    let data: unknown;
    try { data = JSON.parse(m[1].trim()); } catch { continue; }
    const items: Record<string, unknown>[] = [];
    const walk = (x: unknown) => {
      if (Array.isArray(x)) x.forEach(walk);
      else if (x && typeof x === "object") {
        const o = x as Record<string, unknown>;
        items.push(o);
        if (o["@graph"]) walk(o["@graph"]);
      }
    };
    walk(data);
    for (const o of items) {
      const type = String(o["@type"] ?? "");
      if (!/Product|Offer|Car|Vehicle|Accommodation|Apartment|House|Residence|Thing/i.test(type) && !o.offers) continue;
      d.title ??= o.name ? decode(String(o.name)) : undefined;
      d.description ??= o.description ? decode(String(o.description)) : undefined;
      const offers = (Array.isArray(o.offers) ? o.offers[0] : o.offers) as Record<string, unknown> | undefined;
      d.price ??= toPrice(offers?.price ?? offers?.lowPrice ?? o.price);
      d.currency ??= (offers?.priceCurrency ?? o.priceCurrency) ? String(offers?.priceCurrency ?? o.priceCurrency) : undefined;
      const img = o.image;
      for (const i of Array.isArray(img) ? img : img ? [img] : []) {
        const u = typeof i === "string" ? i : (i as Record<string, unknown>)?.url;
        if (typeof u === "string") d.images.push(u);
      }
    }
  }
}

function pageText(html: string): string {
  return decode(html.replace(/<script[\s\S]*?<\/script>|<style[\s\S]*?<\/style>|<noscript[\s\S]*?<\/noscript>/gi, " ")
    .replace(/<[^>]+>/g, " ")).slice(0, 12000);
}

function safeUrl(raw: string): URL | null {
  try {
    const u = new URL(raw.trim());
    if (!/^https?:$/.test(u.protocol)) return null;
    if (/^(localhost|127\.|10\.|192\.168\.|169\.254\.|0\.|\[)/.test(u.hostname) || /\.(local|internal)$/.test(u.hostname)) return null;
    return u;
  } catch {
    return null;
  }
}

async function gemini(parts: unknown[]): Promise<Record<string, unknown> | null> {
  const key = Deno.env.get("GEMINI_API_KEY");
  if (!key) return null;
  for (const model of await geminiModels(key)) {
    try {
      const res = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${key}`, {
        method: "POST",
        signal: AbortSignal.timeout(22000),
        headers: { "content-type": "application/json" },
        body: JSON.stringify({
          contents: [{ parts }],
          generationConfig: {
            responseMimeType: "application/json", temperature: 0.2,
            ...(/gemini-3/.test(model) ? { thinkingConfig: { thinkingLevel: "low" } }
              : /gemini-2\.5/.test(model) ? { thinkingConfig: { thinkingBudget: 0 } } : {}),
          },
        }),
      });
      if (!res.ok) {
        const t = await res.text();
        await reportStatus("gemini", false, `${model}: ${res.status} ${t.slice(0, 120)}`);
        if ([429, 404, 500, 503].includes(res.status)) continue;
        return null;
      }
      await reportStatus("gemini", true);
      const out = await res.json();
      const text = out?.candidates?.[0]?.content?.parts?.map((p: { text?: string }) => p.text ?? "").join("") ?? "";
      return JSON.parse(text.replace(/^```json|```$/g, "").trim());
    } catch {
      continue;
    }
  }
  return null;
}

const ASK = `This is a classified ad (for sale / for rent) from a marketplace. Return JSON only:
{"title": string (short, the item), "description": string (the seller's details, keep their language, up to 800 chars, no phone numbers),
 "price": number or null (the asking price only, digits), "currency": "EGP"|"SAR"|"AED"|"USD"|... or null}
If it isn't an ad, return {"title": null}.`;

/** Copy photos to our storage so the ad doesn't break when the other site deletes them. */
async function copyImages(urls: string[], user: string): Promise<string[]> {
  const out: string[] = [];
  const seen = new Set<string>();
  for (const raw of urls) {
    if (out.length >= 6) break;
    const u = safeUrl(raw);
    if (!u || seen.has(u.href)) continue;
    seen.add(u.href);
    try {
      const res = await safeFetch(u.href, { headers: { "user-agent": UA }, signal: AbortSignal.timeout(10000) });
      if (!res) continue;
      const type = res.headers.get("content-type") ?? "";
      if (!res.ok || !type.startsWith("image/")) continue;
      const bytes = new Uint8Array(await res.arrayBuffer());
      if (bytes.length < 3000 || bytes.length > 6_000_000) continue; // icons / too big
      const ext = type.includes("png") ? "png" : type.includes("webp") ? "webp" : "jpg";
      const path = `import/${user}/${crypto.randomUUID()}.${ext}`;
      const { error } = await supabase.storage.from("listing-images").upload(path, bytes, { contentType: type, upsert: false });
      if (error) continue;
      out.push(supabase.storage.from("listing-images").getPublicUrl(path).data.publicUrl);
    } catch {
      continue;
    }
  }
  return out;
}

Deno.serve(withCors(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const jwt = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: auth } = await supabase.auth.getUser(jwt);
    const user = auth?.user;
    if (!user) return json({ error: "login" }, 401);

    const { data: own } = await supabase.from("user_limits").select("imports_per_day").eq("user_id", user.id).maybeSingle();
    const limit = typeof own?.imports_per_day === "number" ? own.imports_per_day : DEFAULT_LIMIT;
    const { data: ok } = await supabase.rpc("take_search_quota", { p_key: `imp:${user.id}`, p_limit: limit });
    if (ok !== true) return json({ error: "limit", limit }, 429);

    const body = await req.json().catch(() => ({}));
    const d: Draft = { images: [] };
    let source = "";

    if (body.url) {
      const u = safeUrl(String(body.url));
      if (!u) return json({ error: "bad_link" }, 400);
      source = u.hostname.replace(/^www\./, "");
      // The app reads the page itself when it can (sites like dubizzle block servers but not phones).
      let html = typeof body.html === "string" ? body.html.slice(0, 2_000_000) : "";
      if (!html) try {
        const res = await safeFetch(u.href, {
          headers: { "user-agent": UA, "accept-language": "ar,en;q=0.8", accept: "text/html" },
          signal: AbortSignal.timeout(12000),
        });
        if (!res) return json({ error: "bad_link", source }, 400);
        if (!res.ok) return json({ error: "page_blocked", status: res.status, source }, 422);
        html = (await res.text()).slice(0, 2_000_000);
      } catch {
        return json({ error: "page_blocked", source }, 422);
      }
      fromJsonLd(html, d);
      d.title ??= meta(html, "og:title")[0] ?? decode(html.match(/<title[^>]*>([^<]*)<\/title>/i)?.[1] ?? "");
      d.description ??= meta(html, "og:description")[0] ?? meta(html, "description")[0];
      d.price ??= toPrice(meta(html, "product:price:amount")[0] ?? meta(html, "og:price:amount")[0] ?? meta(html, "price")[0]);
      d.currency ??= meta(html, "product:price:currency")[0] ?? meta(html, "og:price:currency")[0] ?? meta(html, "priceCurrency")[0];
      d.images.push(...meta(html, "og:image"), ...meta(html, "og:image:url"), ...meta(html, "twitter:image"));
      // Not enough from the share data: let Gemini read the page text.
      if (!d.title || !d.price || !d.description || (d.description?.length ?? 0) < 30) {
        const g = await gemini([{ text: `${ASK}\n\nPage (${source}):\n${pageText(html)}` }]);
        if (g?.title) {
          d.title = d.title || String(g.title);
          if (!d.description || d.description.length < 30) d.description = g.description ? String(g.description) : d.description;
          d.price ??= toPrice(g.price);
          d.currency ??= g.currency ? String(g.currency) : undefined;
        }
      }
    } else if (body.image) {
      const image = String(body.image);
      if (image.length > 3_000_000) return json({ error: "bad_image" }, 400);
      const head = atob(image.slice(0, 24));
      const mime = head.startsWith("\xFF\xD8") ? "image/jpeg" : head.startsWith("\x89PNG") ? "image/png"
        : head.startsWith("RIFF") ? "image/webp" : /ftyp(heic|heix|mif1)/.test(head) ? "image/heic" : "";
      if (!mime) return json({ error: "bad_image" }, 400);
      source = "screenshot";
      const g = await gemini([{ text: ASK + "\nThe picture is a screenshot of the ad." }, { inline_data: { mime_type: mime, data: image } }]);
      if (!g) return json({ error: "ai_failed" }, 502);
      d.title = g.title ? String(g.title) : undefined;
      d.description = g.description ? String(g.description) : undefined;
      d.price = toPrice(g.price);
      d.currency = g.currency ? String(g.currency) : undefined;
    } else {
      return json({ error: "bad_request" }, 400);
    }

    if (!d.title) return json({ error: "not_an_ad", source }, 422);
    // Pick the section for the seller (they can change it before posting).
    const cats = await leafCategories();
    if (d.category == null || !cats.ids.has(d.category)) {
      const g = await gemini([{ text: `Pick the best category for this marketplace ad. Return JSON only: {"category_id": number}\n` +
        `Ad title: ${d.title}\nAd details: ${(d.description ?? "").slice(0, 600)}\nCategories:\n${cats.list}` }]);
      const id = Number(g?.category_id);
      d.category = cats.ids.has(id) ? id : undefined;
    }
    // Tidy: no phone numbers or site names in the text.
    const clean = (s?: string) => s?.replace(/(\+?\d[\d\s-]{8,}\d)/g, "").replace(/\s*[-|–]\s*(OLX|dubizzle|Dubizzle|opensooq|haraj|حراج|السوق المفتوح)[^\n]*$/i, "").trim();
    const images = await copyImages(d.images, user.id);
    await supabase.from("app_status").upsert({ key: "import_listing", ok: true, detail: `${source}: ${images.length} photos`, updated_at: new Date().toISOString() });
    return json({
      title: clean(d.title)?.slice(0, 120),
      description: clean(d.description)?.slice(0, 3000),
      price: d.price ?? null,
      currency: d.currency ?? null,
      images,
      category_id: d.category ?? null,
      source,
    });
  } catch (e) {
    console.error(e);
    return json({ error: "server", detail: String(e).slice(0, 160) }, 500);
  }
}));
