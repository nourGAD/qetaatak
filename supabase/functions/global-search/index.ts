// قطعتك / Qetaatak — search online stores (Supabase Edge Function, Deno)
//
// Called by the app:  POST { "q": "iphone 15", "category_id": 12? }
// Returns:            { "products": [...], "live": true|false }
//
// Sources:
//   1. Products already in external_products (affiliate feeds you import, or earlier searches)
//   2. Google (Serper.dev, SERPER_API_KEY) and SerpApi (SERPAPI_KEY, backup + Amazon + Jobs).
//      Every search is cached for CACHE_HOURS and there is a DAILY_LIMIT, so the
//      free SerpApi plan (250 searches/month) isn't used up.
//
// Secrets (Edge Functions → Secrets):
//   SERPAPI_KEY   (optional — without it only imported products are returned)
//   DAILY_LIMIT   (optional, default 30 with Serper / 20 without: new outside searches per day)
//   USER_DAILY_LIMIT (optional, default 10 new outside searches per person per day; 0 = off)
//   CACHE_HOURS   (optional, default 72)
// Deploy with "Verify JWT" OFF (the app calls it with the publishable key).

import { extractPageImage, safeExternalUrl, youtubeVideo, matchesSite, cacheKey, uniqueLinks, categoryTitleMatches, coursePage, normalizeEgyptianSearch, allowFashionBrands, legitimateSoftwareTitle, boatQuery, relevantWebTitle } from "./search_rules.ts";
import { refreshSheet, currencies } from "./sheet.ts";
import { refreshAutoDeals } from "./auto_deals.ts";
import { refreshAdmitadCoupons } from "./partner_coupons.ts";
import { refreshAwinCoupons } from "./awin_coupons.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { withCors } from "../_shared/cors.ts";
import { fetchRetry } from "../_shared/http.ts";
import { refreshGold, refreshNews } from "./news.ts";
import { refreshMaterials } from "./materials.ts";
import { refreshJobs } from "./jobs_auto.ts";
import { reportStatus } from "../_shared/status.ts";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);
const SERPAPI_KEY = Deno.env.get("SERPAPI_KEY") ?? "";
// Serper.dev (much cheaper than SerpApi) is used first for Google web/images; SerpApi is the backup
// and is still used for the Amazon and Google Jobs engines.
const SERPER_KEY = Deno.env.get("SERPER_API_KEY") ?? "";
const DAILY_LIMIT = Number(Deno.env.get("DAILY_LIMIT") ?? (SERPER_KEY ? "30" : "20"));
// New online searches one person (account, or device when logged out) can start per day.
const USER_DAILY_LIMIT = Number(Deno.env.get("USER_DAILY_LIMIT") ?? "10");
// Same, for people who aren't logged in (counted per device).
const GUEST_DAILY_LIMIT = Number(Deno.env.get("GUEST_DAILY_LIMIT") ?? "6");
const CACHE_HOURS = Number(Deno.env.get("CACHE_HOURS") ?? "72");

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const normalise = normalizeEgyptianSearch;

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

const SELECT = "id, provider, source, title, price, currency, image_url, product_url, rating, reviews_count, category_id, previous_price, price_dropped_at, low_30, high_30, tracked_since";

async function fromDatabase(q: string, categoryId: number | null, browse: boolean) {
  const safe = q.replace(/[^\p{L}\p{N}\s-]/gu, " ").trim().replace(/\s+/g, " ");
  if (!browse && !safe) return [];
  let req = supabase.from("external_products").select(SELECT)
    .not("provider", "like", "auto-deals:%")
    .not("provider", "like", "web-link:%")
    .order("updated_at", { ascending: false }).limit(60);
  if (categoryId) {
    const { data: ids, error } = await supabase.rpc("category_subtree", { p_id: categoryId });
    if (error) throw error;
    req = req.in("category_id", ids?.length ? ids : [categoryId]);
  }
  if (!browse) req = req.or(`and(or(query.is.null,and(query.not.like.lessons:*,query.not.like.deals:*)),or(query.eq."${safe}",title.ilike."%${safe}%"))`);
  const { data, error } = await req;
  if (error) throw error;
  return cleanOffers(uniqueLinks((data ?? []).filter(p => safeExternalUrl(p.product_url))))
    .map(p => ({ ...p, product_url: withAffiliate(p.product_url) }));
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

/**
 * Google web / images: Serper.dev first, SerpApi if Serper isn't set or fails.
 * The answer always has SerpApi's shape (organic_results / images_results).
 * Other engines (amazon, google_jobs) go to SerpApi only.
 */
async function serp(params: Record<string, string>) {
  if (SERPER_KEY && (params.engine === "google" || params.engine === "google_images")) {
    const json = await serper(params.engine === "google" ? "search" : "images", params.q);
    if (json) return json;
  }
  if (!SERPAPI_KEY) return null;
  return await serpApi(params);
}

async function serper(kind: "search" | "images" | "shopping" | "videos", q: string) {
  try {
    const res = await fetch(`https://google.serper.dev/${kind}`, {
      method: "POST",
      headers: { "X-API-KEY": SERPER_KEY, "Content-Type": "application/json" },
      body: JSON.stringify({ q, gl: "eg", hl: kind === "shopping" || kind === "videos" ? "ar" : "en", num: 10 }),
      signal: AbortSignal.timeout(15000),
    });
    const json = await res.json().catch(() => ({}));
    const info = (lastSerpInfo.serper ??= {} as Record<string, unknown>) as Record<string, unknown>;
    info[kind] = res.ok ? "ok" : `${res.status} ${json.message ?? ""}`.trim();
    if (!res.ok) {
      console.error("Serper error", kind, res.status, json.message);
      await reportStatus("serper", false, `${res.status} ${json.message ?? ""}`.trim());
      return null;
    }
    await reportStatus("serper", true);
    // deno-lint-ignore no-explicit-any
    const j = json as any;
    if (kind === "search") {
      return { organic_results: (j.organic ?? []).map((r: any) => ({ title: r.title, link: r.link, snippet: r.snippet,
        displayed_link: r.link, thumbnail: r.imageUrl ?? null, rich_snippet: {} })) };
    }
    if (kind === "images") {
      return { images_results: (j.images ?? []).map((r: any) => ({ title: r.title, link: r.link,
        thumbnail: r.thumbnailUrl ?? r.imageUrl, original: r.imageUrl })) };
    }
    return j;
  } catch (e) {
    console.error("Serper failed", kind, e);
    return null;
  }
}

async function serpApi(params: Record<string, string>) {
  const url = new URL("https://serpapi.com/search.json");
  for (const [k, v] of Object.entries(params)) url.searchParams.set(k, v);
  url.searchParams.set("api_key", SERPAPI_KEY);
  const res = await fetchRetry(url, {}, { timeoutMs: 15000, retries: 1 });
  const json = await res.json().catch(() => ({}));
  lastSerpInfo[params.engine] = { status: res.status, error: json.error };
  if (!res.ok || json.error) {
    console.error("SerpApi error", params.engine, res.status, json.error);
    await reportStatus("serpapi", false, `${res.status} ${json.error ?? ""}`.trim());
    return null;
  }
  await reportStatus("serpapi", true);
  return json;
}

const num = (v: unknown) => (typeof v === "number" ? v : null);

/** Amazon Egypt: prices in EGP with star ratings. */
async function fromAmazon(q: string, categoryId: number | null): Promise<Product[]> {
  const json = SERPAPI_KEY
    ? await serpApi({ engine: "amazon", k: q, amazon_domain: Deno.env.get("AMAZON_DOMAIN") ?? "amazon.eg" })
    : null;
  // SerpApi out of searches (or not set): Amazon products through Google Images.
  if (!json) return SERPER_KEY ? await fromGoogleImages(q, "amazon.eg", categoryId) : [];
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
  "waffarha.com": "وفرها Waffarha",
  "talabat.com": "طلبات Talabat",
  "breadfast.com": "Breadfast",
  "spinneys-egypt.com": "Spinneys",
  "hyperone.com.eg": "HyperOne",
  "amazon.eg": "Amazon.eg",
  "namshi.com": "Namshi",
  "homzmart.com": "Homzmart",
  "hatla2ee.com": "Hatla2ee",
  "aqarmap.com.eg": "Aqarmap",
  "propertyfinder.eg": "Property Finder",
  "opensooq.com": "OpenSooq",
  "mobileshop.eg": "Mobile Shop",
  "dubaiphone.net": "Dubai Phone",
  "cairosales.com": "Cairo Sales",
  "maxfashion.com": "Max Fashion",
  "ikea.com": "IKEA",
  "el-ezaby.com": "El Ezaby",
  "mumzworld.com": "Mumzworld",
  "contactcars.com": "ContactCars",
  "yallamotor.com": "YallaMotor",
  "shein.com": "SHEIN",
  "jamalon.com": "Jamalon",
  "etenders.gov.eg": "بوابة التعاقدات العامة",
  "globaltenders.com": "GlobalTenders",
  "udemy.com": "Udemy",
  "coursera.org": "Coursera",
  "edraak.org": "إدراك Edraak",
  "almentor.net": "almentor",
  "maharatech.gov.eg": "Mahara-Tech",
  "khanacademy.org": "Khan Academy",
  "sigma-computer.com": "Sigma Computer",
  "adidas.com.eg": "adidas مصر",
  "lcwaikiki.eg": "LC Waikiki",
  "activ.eg": "Activ أبو العلا",
  "zara.com": "ZARA",
  "hm.com": "H&M",
};

/** A brand named in the search also looks in that brand's own Egyptian store. */
const BRAND_SITES: [RegExp, string][] = [
  [/adidas|اديداس|أديداس/i, "adidas.com.eg"],
  [/waikiki|lcw|وايكيكي|ال ?سي ?وايكيكي/i, "lcwaikiki.eg"],
  [/\bactiv\b|اكتيف|أكتيف|أبو ?العلا|ابو ?العلا/i, "activ.eg"],
  [/\bzara\b|زارا/i, "zara.com/eg"],
  [/h ?& ?m\b|\bhm\b|اتش ?اند ?ام|إتش ?آند ?إم/i, "eg.hm.com"],
  [/shein|شي ?ان/i, "m.shein.com/ar"],
  [/\bmax fashion\b|ماكس فاشن/i, "maxfashion.com/eg"],
  [/namshi|نمشي/i, "namshi.com"],
  // Clothes searched from the home page (no section picked): the fashion stores.
  [/ملابس|هدوم|لبس|تيشيرت|تي ?شيرت|قميص|بنطلون|جينز|فستان|عباي[ةه]|جاكيت|جاكت|هودي|بلوز[ةه]|جيب[ةه]|بيجام[ةه]|سويت ?شيرت|كوتشي|جزم[ةه]|حذاء|شوز|\b(t-?shirt|shirt|jeans|dress|hoodie|jacket|sneakers?|shoes)\b/i, "namshi.com"],
  [/ملابس|هدوم|لبس|تيشيرت|بنطلون|جينز|فستان|جاكيت|هودي|بيجام[ةه]|\b(t-?shirt|jeans|dress|hoodie|jacket)\b/i, "lcwaikiki.eg"],
  [/كوتشي|جزم[ةه]|حذاء|شوز|رياض[يى]|ترينج|\b(sneakers?|shoes|sportswear|tracksuit)\b/i, "activ.eg"],
];
function brandSites(q: string): string[] {
  return [...new Set(BRAND_SITES.filter(([re]) => re.test(q)).map(([, site]) => site))].slice(0, 4);
}

/** Which stores to look in, by the top category of the search (each store = 1 search). */
const BASE_SITES = ["noon.com", "jumia.com.eg", "dubizzle.com.eg", "eg.opensooq.com"];
const EXTRA_SITES: Record<string, string[]> = {
  "": ["btech.com", "2b.com.eg", "raneen.com"], // search from home, no category
  "Mobiles & Electronics": ["btech.com", "2b.com.eg", "mobileshop.eg", "dubaiphone.net"],
  "Home Appliances": ["btech.com", "2b.com.eg", "raneen.com", "cairosales.com"],
  "Furniture & Home": ["homzmart.com", "ikea.com/eg", "raneen.com"],
  "Fashion": ["namshi.com", "lcwaikiki.eg", "maxfashion.com/eg"],
  "Sports & Fitness": ["activ.eg", "adidas.com.eg"],
  "Software & Apps": ["microsoft.com", "adobe.com", "eset.com", "norton.com"],
  "Watches & Jewelry": ["namshi.com"],
  "Beauty & Personal Care": ["namshi.com", "el-ezaby.com"],
  "Health & Medical": ["el-ezaby.com"],
  "Clinics & Pharmacies": ["vezeeta.com", "el-ezaby.com", "chefaa.com"],
  "Kids & Baby": ["mumzworld.com", "namshi.com"],
  "Offers & Deals": ["carrefouregypt.com", "hyperone.com.eg"],
};
// Only these stores for categories where the big shops don't sell.
const ONLY_SITES: Record<string, string[]> = {
  "Vehicles": ["dubizzle.com.eg", "hatla2ee.com", "contactcars.com", "eg.opensooq.com"],
  "Real Estate": ["dubizzle.com.eg", "aqarmap.com.eg", "propertyfinder.eg", "eg.opensooq.com"],
  "Clinics & Pharmacies": ["vezeeta.com", "el-ezaby.com", "chefaa.com", "yodawy.com", "almokhtabar.com", "alborglaboratories.com"],
  "Hotels & Resorts": ["booking.com", "agoda.com", "almosafer.com", "tripadvisor.com", "expedia.com", "hotels.com"],
};
// Most stores asked per search (each is one paid search).
const MAX_SITES = Number(Deno.env.get("MAX_SITES") ?? "7");

/** Names (English) of a category and its parents, leaf first. */
/** Arabic names of categories already looked up (same order as categoryNames). */
const arabicNames = new Map<string, string>();

async function categoryNames(categoryId: number | null): Promise<string[]> {
  const names: string[] = [];
  let id = categoryId;
  for (let i = 0; id && i < 5; i++) {
    const { data } = await supabase.from("categories").select("parent_id, name_en, name_ar").eq("id", id).maybeSingle();
    if (!data) break;
    names.push(data.name_en ?? "");
    if (data.name_en && data.name_ar) arabicNames.set(data.name_en, data.name_ar);
    id = data.parent_id;
  }
  return names;
}

async function rootCategoryName(categoryId: number | null): Promise<string> {
  const names = await categoryNames(categoryId);
  return names[names.length - 1] ?? "";
}

// ---- Cars: search car sites, never toy cars.
const CAR_WORDS = new RegExp([
  "عربي[ةه]", "عربيات", "سيار[ةه]", "سيارات", "موتوسيكل", "موتسيكل", "\\bcars?\\b", "\\bsuv\\b",
  "تويوتا", "toyota", "هيونداي", "هيونداى", "hyundai", "كيا", "\\bkia\\b", "نيسان", "nissan", "شيفرولي[هة]", "chevrolet",
  "مرسيدس", "mercedes", "بي ?ام", "\\bbmw\\b", "فيات", "\\bfiat\\b", "رينو", "renault", "بيجو", "peugeot", "سكودا", "skoda",
  "اوبل", "أوبل", "opel", "ميتسوبيشي", "mitsubishi", "سوزوكي", "suzuki", "هوندا", "honda", "فولكس", "volkswagen",
  "شيري", "تشيري", "chery", "\\bbyd\\b", "ام ?جي", "\\bmg\\d?\\b", "جيلي", "geely", "لادا", "\\blada\\b", "فورد", "\\bford\\b",
  "مازدا", "mazda", "اودي", "أودي", "\\baudi\\b", "دايو", "daewoo", "بروتون", "proton", "هافال", "haval", "شانجان", "changan",
  "جيتور", "jetour", "جيب", "\\bjeep\\b", "سيتروين", "citroen", "كورولا", "corolla", "النترا", "إلنترا", "elantra", "توسان", "tucson",
  "سيراتو", "cerato", "صني", "\\bsunny\\b", "لانسر", "lancer", "افيو", "aveo", "ماتيز", "اكسنت", "accent", "سبورتاج", "sportage",
  "لوجان", "logan", "سيات", "\\bseat\\b", "تيجو", "tiggo", "كوبرا", "cupra",
].join("|"), "i");
const PART_WORDS = /قطع|غيار|فلتر|تيل|بطاري[ةه]|كاوتش|[اإ]طار|زيت|رادياتير|مساعدين|شكمان|فانوس|مراي[اةه]|كشاف|بوجي[هة]|سير |دبرياج|ف?رامل|جنط|parts?\b|filter|tyres?|tires?|battery|brake|\boil\b|clutch|rims?\b/i;
const TOY_WORDS = new RegExp([
  "لعب[ةه]?", "\\btoys?\\b", "ريموت", "remote control", "\\brc\\b", "die-?\\s?cast", "مجسم", "scale model", "\\b1[:/]\\d{2}\\b",
  "hot ?wheels", "lego", "ليجو", "majorette", "bburago", "maisto", "miniature", "مصغر[ةه]?", "ميدالي[ةه]", "keychain", "key chain",
  "(سيار[ةه]|عربي[ةه]|\\bcar)\\s*(لل)?[اأ]طفال", "\\bkids?\\b", "for children", "ride[- ]on", "puzzle", "بازل", "cake topper",
  "t-?shirt", "تي ?شيرت", "poster", "بوستر", "sticker", "ستيكر", "بلاي ?دو",
  "[اأ]طفال", "للاطفال", "children", "toddler", "\\bages? \\d", "building block", "meccano", "puzzle", "كتاب", "\\bbook\\b",
  "online shopping egypt", "plush", "stuffed", "دمي[ةه]", "محشو", "figurine",
].join("|"), "i");

// ---- Categories searched in their own sites, with a proper phrase (their English name finds books and toys).
interface Special { q?: string; sites?: string[]; amazon?: boolean; strict?: boolean }
const ANIMAL_SITES = ["dubizzle.com.eg", "eg.opensooq.com"];
const FARM_SITES = ["dubizzle.com.eg", "eg.opensooq.com"]; // noon brought garlic peelers for "farm equipment"
const FRESH_SITES = ["carrefouregypt.com", "hyperone.com.eg", "breadfast.com", "spinneys-egypt.com"];
const ANIMAL: Special = { sites: ANIMAL_SITES, amazon: false, strict: true };
const HOTEL_SITES = ["booking.com", "agoda.com", "almosafer.com", "tripadvisor.com", "expedia.com", "hotels.com"];
const CLINIC_SITES = ["vezeeta.com", "el-ezaby.com", "chefaa.com", "yodawy.com", "almokhtabar.com", "alborglaboratories.com"];
const SPECIAL: Record<string, Special> = {
  "Agriculture & Livestock": { q: "مواشي ومستلزمات زراعية للبيع", sites: FARM_SITES, amazon: false, strict: true },
  "Livestock": { ...ANIMAL, q: "مواشي للبيع" },
  "Cattle & Buffalo": { ...ANIMAL, q: "عجول وجاموس للبيع" },
  "Sheep & Goats": { ...ANIMAL, q: "خرفان وماعز للبيع" },
  "Camels": { ...ANIMAL, q: "جمال للبيع" },
  "Horses & Donkeys": { ...ANIMAL, q: "خيول للبيع" },
  "Rabbits": { ...ANIMAL, q: "أرانب للبيع" },
  "Eid Sacrifice Animals": { ...ANIMAL, q: "أضاحي عجول وخرفان للبيع" },
  "Poultry": { ...ANIMAL, q: "طيور وفراخ وبط للبيع" },
  "Fish Farming": { ...ANIMAL, q: "زريعة سمك ومزارع سمكية" },
  "Feed & Fertilizers": { q: "أعلاف وأسمدة", sites: FARM_SITES },
  "Plants & Seedlings": { q: "شتلات ونباتات للبيع", sites: FARM_SITES },
  "Farm Equipment": { q: "معدات زراعية للبيع", sites: FARM_SITES },
  "Veterinary Supplies": { q: "مستلزمات بيطرية", sites: FARM_SITES },
  "Beekeeping & Honey": { q: "عسل نحل ومناحل", sites: ["dubizzle.com.eg", "eg.opensooq.com", "jumia.com.eg", "breadfast.com"] },
  "Fruits & Vegetables": { q: "فواكه وخضار طازجة", sites: FRESH_SITES, amazon: false, strict: true },
  "Fruits": { q: "فاكهة طازجة" },
  "Vegetables": { q: "خضار طازج" },
  "Dates": { q: "بلح وتمر" },
  "Wholesale Crops": { q: "محاصيل زراعية بالجملة", sites: ANIMAL_SITES },
  "Meat, Dairy & Eggs": { q: "لحوم وألبان وبيض", sites: FRESH_SITES, amazon: false, strict: true },
  "Meat": { q: "لحم بقري" },
  "Poultry Meat": { q: "فراخ طازجة" },
  "Fish & Seafood": { q: "سمك طازج" },
  "Dairy & Cheese": { q: "جبن وألبان" },
  "Eggs": { q: "بيض" },

  // Main categories: only the shops that sell that kind of thing.
  "Mobiles & Electronics": { sites: ["btech.com", "2b.com.eg", "mobileshop.eg", "dubaiphone.net", "noon.com", "jumia.com.eg"], strict: true },
  "Laptops & Computers": { sites: ["sigma-computer.com", "2b.com.eg", "btech.com", "noon.com", "jumia.com.eg"], strict: true },
  "Home Appliances": { sites: ["btech.com", "2b.com.eg", "raneen.com", "cairosales.com", "noon.com", "jumia.com.eg"], strict: true },
  "Furniture & Home": { sites: ["homzmart.com", "ikea.com/eg", "raneen.com", "dubizzle.com.eg", "eg.opensooq.com"], amazon: false, strict: true },
  "Fashion": { sites: ["namshi.com", "lcwaikiki.eg", "maxfashion.com/eg", "m.shein.com/ar", "noon.com", "jumia.com.eg"], amazon: false, strict: true },
  "Watches & Jewelry": { sites: ["namshi.com", "noon.com", "jumia.com.eg"], strict: true },
  "Beauty & Personal Care": { sites: ["el-ezaby.com", "namshi.com", "noon.com", "jumia.com.eg"], strict: true },
  "Health & Medical": { sites: ["el-ezaby.com", "noon.com", "jumia.com.eg"], strict: true },
  // Clinics & pharmacies: offers and prices from booking sites, pharmacy chains and labs.
  "Clinics & Pharmacies": { q: "عروض وخصومات عيادات وصيدليات ومعامل تحاليل", sites: CLINIC_SITES, amazon: false, strict: true },
  "Clinics & Doctors": { q: "كشف دكتور عيادة سعر الكشف خصم", sites: ["vezeeta.com", "dubizzle.com.eg", "eg.opensooq.com"] },
  "Pharmacies": { q: "عروض صيدلية خصم أدوية ومستحضرات", sites: ["el-ezaby.com", "chefaa.com", "yodawy.com", "vezeeta.com"] },
  "Labs & Radiology": { q: "عروض تحاليل طبية وأشعة باقة تحاليل", sites: ["almokhtabar.com", "alborglaboratories.com", "vezeeta.com"] },
  "Dental & Cosmetic Centers": { q: "عروض تقويم وزراعة أسنان وتجميل", sites: ["vezeeta.com", "dubizzle.com.eg", "eg.opensooq.com"] },
  "Physio & Home Nursing": { q: "علاج طبيعي وتمريض منزلي", sites: ["vezeeta.com", "dubizzle.com.eg", "eg.opensooq.com"] },
  "Medical Offers & Packages": { q: "عروض طبية باقات كشف وتحاليل خصم", sites: CLINIC_SITES },
  "Kids & Baby": { sites: ["mumzworld.com", "noon.com", "jumia.com.eg"] },
  "Sports & Fitness": { sites: ["activ.eg", "adidas.com.eg", "noon.com", "jumia.com.eg", "dubizzle.com.eg"], strict: true },
  "Software & Apps": { q: "برامج كمبيوتر ومفاتيح تفعيل software license", sites: ["microsoft.com", "adobe.com", "eset.com", "norton.com"], amazon: true },
  "PC & Laptop Software": { q: "ويندوز أوفيس مفتاح تفعيل Windows Office license" },
  "Antivirus & Security": { q: "برنامج حماية أنتي فيروس Kaspersky ESET Norton" },
  "Design & Editing Software": { q: "اشتراك Adobe برامج تصميم ومونتاج" },
  "Mobile Apps & Subscriptions": { q: "كروت اشتراك تطبيقات Google Play App Store" },
  "Games & Gaming Subscriptions": { q: "اشتراك بلايستيشن بلس إكس بوكس جيم باس كروت ألعاب", sites: ["noon.com", "jumia.com.eg", "2b.com.eg"] },
  "Pets": { sites: ANIMAL_SITES, amazon: false, strict: true },
  "Pet Supplies": { q: "مستلزمات قطط وكلاب", sites: ["noon.com", "jumia.com.eg"], amazon: true },
  "Birds": { q: "طيور زينة للبيع" },
  "Real Estate": { sites: ["aqarmap.com.eg", "propertyfinder.eg", "dubizzle.com.eg", "eg.opensooq.com"], amazon: false, strict: true },
  "Services": { sites: ANIMAL_SITES, amazon: false, strict: true },
  "Building & Finishing": { sites: ["dubizzle.com.eg", "eg.opensooq.com", "jumia.com.eg", "noon.com"], amazon: false, strict: true },
  "Construction Materials": { sites: ANIMAL_SITES, amazon: false, strict: true },
  "Electrical Supplies": { sites: ["jumia.com.eg", "noon.com", "dubizzle.com.eg", "eg.opensooq.com"], strict: true },
  "Industrial Machinery": { sites: ANIMAL_SITES, amazon: false, strict: true },
  "Raw Materials": { sites: ANIMAL_SITES, amazon: false, strict: true },
  "Tools & Equipment": { sites: ["jumia.com.eg", "noon.com", "dubizzle.com.eg", "eg.opensooq.com"], strict: true },
  "Fire Safety & Civil Defense": { q: "طفايات ومعدات إطفاء حريق ودفاع مدني", sites: ["jumia.com.eg", "noon.com", "dubizzle.com.eg", "eg.opensooq.com"], amazon: true, strict: true },
  "Fire Extinguishers": { q: "طفاية حريق", sites: ["jumia.com.eg", "noon.com", "dubizzle.com.eg"], amazon: true, strict: true },
  "Fire Alarm Systems": { q: "نظام إنذار حريق كاشف دخان", sites: ["jumia.com.eg", "noon.com", "dubizzle.com.eg", "eg.opensooq.com"], amazon: true, strict: true },
  "Fire Hoses & Cabinets": { q: "صندوق حريق خرطوم إطفاء", sites: ["dubizzle.com.eg", "eg.opensooq.com", "jumia.com.eg"], amazon: false, strict: true },
  "Safety Gear & PPE": { q: "مهمات وقاية وسلامة مهنية خوذة سيفتي", sites: ["jumia.com.eg", "noon.com", "dubizzle.com.eg"], amazon: true, strict: true },
  "Emergency Signs & Lights": { q: "كشاف طوارئ ولافتات مخرج طوارئ", sites: ["jumia.com.eg", "noon.com", "dubizzle.com.eg"], amazon: true, strict: true },
  "Fire Safety Services": { q: "تركيب وصيانة أنظمة إطفاء حريق وتراخيص دفاع مدني", sites: ["dubizzle.com.eg", "eg.opensooq.com"], amazon: false, strict: true },
  "Motorcycle Parts": { q: "قطع غيار موتوسيكلات", sites: ["dubizzle.com.eg", "eg.opensooq.com", "jumia.com.eg", "noon.com"], amazon: true, strict: true },
  "Solar Energy": { q: "ألواح طاقة شمسية انفرتر", sites: ["dubizzle.com.eg", "eg.opensooq.com", "jumia.com.eg"], amazon: false, strict: true },
  "Industrial Automation": { q: "PLC معدات تحكم صناعي" },
  "Restaurant Equipment": { q: "معدات مطاعم وفنادق للبيع" },
  "Packaging": { q: "ماكينات تعبئة وتغليف" },
  "Printing Equipment": { q: "ماكينة طباعة printer", sites: ["dubizzle.com.eg", "eg.opensooq.com", "jumia.com.eg", "noon.com", "2b.com.eg"], amazon: false, strict: true },
  "Commercial Solar Systems": { q: "محطة طاقة شمسية ألواح وانفرتر", sites: ["dubizzle.com.eg", "eg.opensooq.com", "jumia.com.eg"], amazon: false, strict: true },
  "Hotel & Catering Equipment": { q: "معدات تجهيز مطاعم وفنادق ومطابخ مركزية", amazon: false },
  "Warehouse Equipment": { q: "معدات مخازن ورافعات" },
  "Security & Networking": { q: "كاميرات مراقبة وأجهزة شبكات", sites: ["sigma-computer.com", "2b.com.eg", "jumia.com.eg", "noon.com"], strict: true },
  "Robotics & Electronics": { q: "اردوينو روبوتات إلكترونيات", sites: ["jumia.com.eg", "noon.com", "sigma-computer.com"], strict: true },
  "Business & Industrial": { sites: ANIMAL_SITES, amazon: false, strict: true },
  "Crochet & Handmade": { sites: ANIMAL_SITES, amazon: false },
  "Books & Hobbies": { sites: ["jamalon.com", "noon.com", "jumia.com.eg", "dubizzle.com.eg"] },
  "Gifts & Occasions": { sites: ["noon.com", "jumia.com.eg", "dubizzle.com.eg"] },
  "Tenders": { q: "مناقصات في مصر", sites: ["etenders.gov.eg", "globaltenders.com", "dubizzle.com.eg"], amazon: false, strict: true },
  "Government Tenders": { q: "مناقصات حكومية في مصر" },
  "Company Tenders": { q: "مناقصات شركات في مصر" },
  "Auctions": { q: "مزاد علني في مصر" },
  "Requests for Quotes": { q: "طلب عروض أسعار توريد مصر" },
  // Nothing to buy online for these: people's ads only.
  "Homemade Food": { sites: [], amazon: false },
  "Rides & Carpool": { sites: [], amazon: false },
  // Outings: trip offers and activities (Waffarha deals, GetYourGuide tours, agencies' ads on Dubizzle/OpenSooq).
  "Trips & Outings": { q: "رحلات مصر عروض", sites: ["waffarha.com", "getyourguide.com", "dubizzle.com.eg", "eg.opensooq.com"], amazon: false, strict: true },
  "Day Trips": { q: "رحلة يوم واحد" },
  "Sahel & Sokhna Trips": { q: "رحلة الساحل الشمالي العين السخنة" },
  "Red Sea & Sinai Trips": { q: "رحلة شرم الشيخ الغردقة دهب" },
  "Nile Cruises & Upper Egypt": { q: "نايل كروز أسوان الأقصر رحلة" },
  "Safari & Camping": { q: "سفاري كامبينج رحلة" },
  "Activities & Fun": { q: "أنشطة ترفيهية كارتينج باراشوت" },
  "Umrah & Hajj": { q: "رحلات عمرة من مصر", sites: ["dubizzle.com.eg", "eg.opensooq.com"] },
  "Trips Abroad": { q: "رحلات سياحية خارج مصر" },
  // Travel tickets: compared on the booking sites from the Travel screen, not by store search.
  // Tickets, coupons and vouchers people resell.
  "Tickets & Coupons": { q: "تذاكر للبيع", sites: ANIMAL_SITES, amazon: false, strict: true },
  "Concert & Show Tickets": { q: "تذاكر حفلة للبيع" },
  "Match Tickets": { q: "تذاكر ماتش للبيع" },
  "Cinema & Theatre": { q: "تذاكر مسرحية سينما" },
  "Discount Coupons": { q: "كوبون خصم" },
  "Gift Cards & Vouchers": { q: "كارت هدية قسيمة شراء" },
  "Memberships & Subscriptions": { q: "اشتراك جيم للتنازل" },
  "Bookings to Transfer": { q: "حجز للتنازل" },
  // Ticket, pet care and help-nearby ads from people on the classifieds sites.
  "Travel & Tickets": { q: "تذاكر سفر للبيع", sites: ANIMAL_SITES, amazon: false, strict: true },
  "Flights": { q: "تذكرة طيران للبيع" },
  "Bus Tickets": { q: "تذاكر أتوبيس" },
  "Trains": { q: "تذاكر قطر" },
  "Hotels & Stays": { q: "حجز فندق شاليه" },
  // Hotels & resorts: prices and offers from booking sites, by destination.
  "Hotels & Resorts": { q: "عروض فنادق مصر سعر الليلة", sites: HOTEL_SITES, amazon: false, strict: true },
  "Hotel Offers": { q: "عروض فنادق خصم إقامة شامل", sites: HOTEL_SITES },
  "North Coast": { q: "فنادق الساحل الشمالي العلمين عروض", sites: HOTEL_SITES },
  "Hurghada & Red Sea": { q: "فنادق الغردقة عروض سعر الليلة", sites: HOTEL_SITES },
  "Sharm El Sheikh & Dahab": { q: "فنادق شرم الشيخ دهب عروض", sites: HOTEL_SITES },
  "Ain Sokhna": { q: "فنادق العين السخنة عروض", sites: HOTEL_SITES },
  "Cairo & Giza Hotels": { q: "فنادق القاهرة الجيزة سعر الليلة", sites: HOTEL_SITES },
  "Luxor & Aswan": { q: "فنادق الأقصر أسوان عروض", sites: HOTEL_SITES },
  "Chalets & Villas": { q: "شاليهات وفيلات للإيجار اليومي", sites: ["dubizzle.com.eg", "eg.opensooq.com", "airbnb.com"] },
  "Private Transfers": { q: "عربية بسواق للرحلات" },
  "Pet Care": { q: "رعاية حيوانات أليفة", sites: ANIMAL_SITES, amazon: false, strict: true },
  "Need a Pet Sitter": { q: "مطلوب رعاية قطط كلاب" },
  "Pet Sitting at Home": { q: "رعاية قطط وكلاب أثناء السفر" },
  "Pet Boarding": { q: "فندق قطط كلاب استضافة" },
  "Dog Walking": { q: "خدمة تمشية كلاب" },
  "Pet Grooming": { q: "جرومينج قطط كلاب" },
  "Vet Home Visits": { q: "دكتور بيطري زيارة منزلية" },
  "Pet Transport": { q: "توصيل حيوانات أليفة" },
  "Pet Training": { q: "تدريب كلاب" },
  "Help Nearby": { q: "خدمات منزلية", sites: ANIMAL_SITES, amazon: false, strict: true },
  "Ask for Help": { q: "مطلوب فني صيانة منزلية" },
  "Home Appliance Repair": { q: "صيانة غسالات ثلاجات تكييفات في المنزل" },
  "Installs & Mounting": { q: "تركيب ستائر براويز رفوف شاشات" },
  "Garden & Watering": { q: "جنايني تنسيق حدائق" },
  "Help for Elderly": { q: "مرافق كبار السن رعاية مسنين" },
  "House Sitting": { q: "حراسة شقة رعاية منزل" },
  "Errands & Shopping": { q: "مشاوير توصيل طلبات" },
  "Car Wash at Your Place": { q: "غسيل سيارات متنقل" },
  "Other Small Jobs": { q: "فني صيانة منزلية" },
  "Free Stuff": { sites: [], amazon: false },
  "Jobs": { sites: [], amazon: false },
  "Partnerships": { sites: [], amazon: false },

  // Leaves whose Arabic name alone is too vague.
  "Men": { q: "ملابس رجالي" },
  "Women": { q: "ملابس حريمي" },
  "Original Brands": { q: "ملابس ماركات أصلية" },
  "Shoes": { q: "أحذية رجالي وحريمي" },
  "Leather Goods": { q: "محافظ وأحزمة وشنط جلد طبيعي" },
  "Bags": { q: "شنط حريمي ورجالي" },
  "Bicycles": { q: "عجلة دراجة للبيع" },
  "Toys": { q: "ألعاب أطفال" },
  "Accessories": { q: "إكسسوارات حريمي" },
  "Watches": { q: "ساعات يد رجالي وحريمي" },
  "Cameras": { q: "كاميرا ديجيتال" },
  "Decor & Lighting": { q: "ديكور منزلي ونجف" },
  "Contractors & Builders": { q: "مقاول تشطيبات وبناء" },
  "Craftsmen": { q: "سباك كهربائي نجار نقاش" },
};
const ANIMAL_WORDS = /(?<![؀-ۿ])(خروف|خرفان|عجل|عجول|جاموس[ةه]?|بقر[ةه]?|ماعز|معز[ةه]?|جمل|[اأإ]ضحي[ةه]|[اأ]ضاحي|مواشي|نعاج|خيول)(?![؀-ۿ])|\b(sheep|goats?|cattle|cows?|camels?)\b/i;

/** The category's own search settings, the closest one first (a leaf's phrase, its parent's sites). */
function specialFor(names: string[], q: string, hasCategory: boolean): Special | null {
  const path = names.length ? names : (!hasCategory && ANIMAL_WORDS.test(q) ? ["Livestock"] : []);
  const found = path.map((n) => SPECIAL[n]).filter((x): x is Special => !!x);
  // A category page looks for its own phrase, or its Arabic name (the English one finds books and toys).
  const leaf = path[0];
  const own = leaf ? (SPECIAL[leaf]?.q ?? arabicNames.get(leaf)) : undefined;
  if (!found.length) return own ? { q: own } : null;
  const pick = <K extends keyof Special>(k: K) => found.find((f) => f[k] !== undefined)?.[k];
  return { q: own, sites: pick("sites"), amazon: pick("amazon"), strict: pick("strict") };
}

interface SearchCtx { cars: boolean; parts: boolean; root: string; names: string[]; special: Special | null; brands: string[] }

async function searchContext(q: string, categoryId: number | null): Promise<SearchCtx> {
  const names = await categoryNames(categoryId);
  const root = names[names.length - 1] ?? "";
  const toyQuery = TOY_WORDS.test(q) || root === "Kids & Baby";
  const marine = !categoryId && boatQuery(q);
  const cars = !marine && !toyQuery && (root === "Vehicles" || (!categoryId && CAR_WORDS.test(q)));
  const parts = cars && (names.some((n) => /Parts/i.test(n)) || PART_WORDS.test(q));
  const special = marine ? { sites: ["dubizzle.com.eg", "eg.opensooq.com"], amazon: false, strict: true } : cars ? null : specialFor(names, q, !!categoryId);
  return { cars, parts, root, names, special, brands: cars || !allowFashionBrands(root, !!categoryId) ? [] : brandSites(q) };
}

/** What to look for when someone opens a car category (its English name alone finds books and toys). */
function carBrowseQuery(names: string[]): string {
  const leaf = (names[0] ?? "").toLowerCase();
  const fixed: Record<string, string> = {
    "vehicles": "سيارات للبيع في مصر",
    "cars for sale": "عربيات مستعملة للبيع في مصر",
    "cars for rent": "سيارات للإيجار",
    "motorcycles": "موتوسيكل للبيع",
    "trucks & trailers": "نقل تريلا للبيع",
    "spare parts": "قطع غيار سيارات",
    "motorcycle parts": "قطع غيار موتوسيكلات",
  };
  if (fixed[leaf]) return fixed[leaf];
  if (names.some((n) => /motorcycle/i.test(n))) return `motorcycle ${leaf} spare parts`;
  if (names.some((n) => /parts/i.test(n))) return `car ${leaf.replace(/ parts$/, "")} spare parts`;
  return `${leaf} سيارات`;
}

// Hatla2ee and others also list cars in the Gulf.
const ABROAD = /\b(saudi|ksa|kuwait|dubai|uae|emirates|jordan|amman|oman|qatar|bahrain|riyadh|jeddah|lebanon|beirut|iraq|morocco|algeria|tunisia|libya)\b|السعودي|الكويت|دبي|الإمارات|الامارات|الأردن|الاردن|سلطنة عمان|في عمان|البحرين|الرياض|جدة|لبنان|بيروت|العراق|المغرب|الجزائر|تونس|ليبيا|ريال|درهم|دينار/i;

// Pages for other countries (prices in dinars/riyals): talabat.com/jordan, namshi.com/kw-ar, amazon.ae...
const ABROAD_URL = /\/(jordan|kuwait|uae|qatar|oman|bahrain|ksa|saudi|iraq|lebanon)(-(ar|en))?(\/|$|\?)|\/(ar|en)-(ae|sa|kw|jo|qa|om|bh)(\/|$)|\/(ae|sa|kw|jo|qa|om|bh)-(ar|en)(\/|$)|\.(ae|sa|com\.kw|com\.jo|com\.qa|com\.om|com\.bh)(\/|$)/i;

// Things that never cost under 1000 pounds: a low price on them is a misread ("17.3 inch" laptop).
const EXPENSIVE = /لاب ?توب|laptop|notebook|macbook|ايفون|آيفون|iphone|galaxy s\d|جالكسي|موبايل|smartphone|تلفزيون|تليفزيون|شاشة \d|smart tv|\btv\b|ثلاج|غسال|تكييف|مكيف|playstation|ps5|ps4|xbox|ipad|tablet|تابلت|كاميرا كانون|canon eos|سيارة|عربية/i;

// Titles that are just a file name or an id ("966f6593-86af-….jpg").
const JUNK_TITLE = /^[\da-f]{8}-[\da-f]{4}|\.(jpe?g|png|webp|gif)(\?|$)/i;

/** Drops toys, Gulf/abroad pages and junk titles from section searches. */
function noToys<T extends { title: string }>(items: T[], ctx: SearchCtx): T[] {
  items = items.filter((p) => !JUNK_TITLE.test(p.title) && categoryTitleMatches(ctx.names[0] ?? "", p.title));
  if (ctx.root === "Software & Apps") items = items.filter((p) => legitimateSoftwareTitle(p.title));
  if (ctx.cars) return items.filter((p) => !TOY_WORDS.test(p.title) && !ABROAD.test(p.title));
  return items.filter((p) => !ABROAD.test(p.title));
}

const CAR_SITES = ["hatla2ee.com", "contactcars.com", "dubizzle.com.eg", "eg.opensooq.com", "egypt.yallamotor.com"];
const PART_SITES = ["dubizzle.com.eg", "eg.opensooq.com", "jumia.com.eg", "noon.com"];

async function sitesFor(categoryId: number | null, ctx?: SearchCtx): Promise<string[]> {
  const list = await baseSitesFor(categoryId, ctx);
  const brands = ctx?.brands ?? [];
  return brands.length ? [...new Set([...brands, ...list])].slice(0, MAX_SITES) : list;
}

async function baseSitesFor(categoryId: number | null, ctx?: SearchCtx): Promise<string[]> {
  const env = Deno.env.get("GOOGLE_SITES");
  if (env) return env.split(",").map((d) => d.trim()).filter(Boolean);
  if (ctx?.cars) return ctx.parts ? PART_SITES : CAR_SITES;
  if (ctx?.special?.sites) return ctx.special.sites.slice(0, MAX_SITES);
  const root = ctx?.root ?? await rootCategoryName(categoryId);
  if (ONLY_SITES[root]) return ONLY_SITES[root].slice(0, MAX_SITES);
  return [...BASE_SITES, ...(EXTRA_SITES[root] ?? (categoryId ? [] : EXTRA_SITES[""]))].slice(0, MAX_SITES);
}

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
      if (!link || !safeExternalUrl(link) || !r.title) return null;
      const shown = String(r.displayed_link ?? "").split(" ")[0];
      const source = siteName(link) ?? (shown ? siteName(shown.startsWith("http") ? shown : `https://${shown}`) : null);
      if (!source || (!matchesSite(link, site) && !matchesSite(link, "google.com") && !matchesSite(link, "google.com.eg"))) return null;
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

/** Store pages that are one product (category and search pages have no single photo or price). */
function isProductPage(source: string, link: string): boolean {
  if (/google\./.test(link)) return true; // hidden target: can't tell
  if (source === "noon") return /\/p\/?(\?|$)|\/p\//.test(link);
  if (source === "Dubizzle (OLX)" || source === "OLX") return /\/ad\//.test(link);
  if (source === "Jumia") return /\.html(\?|$)/.test(link) && !/\/catalog\//.test(link);
  if (source === "Amazon.eg") return /\/dp\/|\/gp\/product\//.test(link);
  if (source === "OpenSooq") return /\/search\/\d+/.test(link);
  return true;
}

/** Reads the product photo (og:image / twitter:image / JSON-LD) from the store page. Best effort, 6 s max. */
async function pagePhoto(link: string): Promise<string | null> {
  if (!safeExternalUrl(link) || !siteName(link) || /google\./.test(link)) return null;
  try {
    const res = await fetch(link, {
      redirect: "follow",
      signal: AbortSignal.timeout(6000),
      headers: {
        "user-agent": "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36",
        "accept-language": "ar-EG,ar;q=0.9,en;q=0.8",
        accept: "text/html",
      },
    });
    if (!res.ok || !res.body) { await res.body?.cancel(); return null; }
    // og:image lives in the head; JSON-LD is often further down, so read more.
    const reader = res.body.getReader();
    let html = "";
    const dec = new TextDecoder();
    while (html.length < 600_000) {
      const { done, value } = await reader.read();
      if (done) break;
      html += dec.decode(value, { stream: true });
      if (/<\/head>/i.test(html) && /og:image|twitter:image/i.test(html)) break;
    }
    reader.cancel().catch(() => {});
    return extractPageImage(html, res.url || link);
  } catch {
    return null;
  }
}

/** Google hides some store addresses behind google.com/goto links: find the real page. */
/**
 * A product page's price, from what stores put in the page for Google:
 * JSON-LD "offers.price", or meta product:price:amount / og:price:amount / itemprop="price".
 */
/** Reads a product page's price; `out.image` gets the store's own picture (og:image). */
async function pagePrice(link: string, out: { image?: string | null } = {}): Promise<number | null> {
  // These block page reads from servers, so don't waste time on them.
  if (!safeExternalUrl(link) || !siteName(link) || /google\.|amazon\.|jumia\.|noon\.com|shein\.com/.test(link)) return null;
  try {
    const res = await fetch(link, {
      redirect: "error",
      signal: AbortSignal.timeout(5000),
      headers: {
        "user-agent": "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36",
        "accept-language": "ar-EG,ar;q=0.9,en;q=0.8",
        accept: "text/html",
      },
    });
    if (!res.ok || !res.body) return null;
    const reader = res.body.getReader();
    let html = "";
    const dec = new TextDecoder();
    while (html.length < 800_000) {
      const { done, value } = await reader.read();
      if (done) break;
      html += dec.decode(value, { stream: true });
    }
    reader.cancel().catch(() => {});
    const img = html.match(/<meta[^>]+property=["']og:image(?::secure_url)?["'][^>]*content=["'](https:\/\/[^"']+)["']/i) ??
      html.match(/<meta[^>]+content=["'](https:\/\/[^"']+)["'][^>]*property=["']og:image["']/i);
    out.image = img ? img[1].replace(/&amp;/g, "&") : null;
    const ok = (v: unknown) => {
      const n = Number(String(v ?? "").replace(/[^\d.]/g, ""));
      return n >= 5 && n < 50_000_000 ? Math.round(n) : null;
    };
    // JSON-LD blocks
    for (const m of html.matchAll(/<script[^>]+application\/ld\+json[^>]*>([\s\S]*?)<\/script>/gi)) {
      const p = m[1].match(/"(?:price|lowPrice)"\s*:\s*"?([\d.,]+)"?/);
      if (p) {
        const v = ok(p[1]);
        if (v) return v;
      }
    }
    const meta = html.match(/<meta[^>]+(?:property|name|itemprop)=["'](?:product:price:amount|og:price:amount|price)["'][^>]*content=["']([^"']+)["']/i) ??
      html.match(/<meta[^>]+content=["']([\d.,]+)["'][^>]*(?:property|name|itemprop)=["'](?:product:price:amount|og:price:amount|price)["']/i);
    if (meta) {
      const v = ok(meta[1]);
      if (v) return v;
    }
    // Last try: the page's own product data (e.g. B.TECH: "price":36990 in its app state).
    for (const m of html.matchAll(/"(?:price|finalPrice|final_price|salePrice|sale_price|special_price)"\s*:\s*"?([\d.,]+)"?/g)) {
      const v = ok(m[1]);
      if (v) return v;
    }
    return null;
  } catch {
    return null;
  }
}

/** Fills missing prices by reading the product pages (free: no paid search), a few at a time. */
async function fillPrices(products: Product[]): Promise<Product[]> {
  // Read pages missing a price, or showing Google's thumbnail instead of the store's picture.
  const missing = products
    .filter((p) => (p.price == null || /gstatic\.com|googleusercontent/.test(p.image_url ?? "")) &&
      !/google\.|amazon\.|jumia\.|noon\.com/.test(p.product_url))
    .slice(0, Number(Deno.env.get("PRICE_READS") ?? "30"));
  let found = 0, images = 0;
  for (let i = 0; i < missing.length; i += 8) {
    await Promise.all(missing.slice(i, i + 8).map(async (p) => {
      const out: { image?: string | null } = {};
      const v = await pagePrice(p.product_url, out);
      const img = out.image;
      if (v && p.price == null) {
        p.price = v;
        found++;
      }
      if (img) {
        p.image_url = img;
        images++;
      }
    }));
  }
  lastSerpInfo.prices = { tried: missing.length, found, images };
  return products;
}

async function resolveLink(link: string): Promise<string> {
  if (!matchesSite(link, "google.com") && !matchesSite(link, "google.com.eg")) return link;
  if (!/\/(goto|url)/.test(new URL(link).pathname)) return link;
  try {
    const res = await fetch(link, { redirect: "manual", signal: AbortSignal.timeout(4000) });
    const loc = res.headers.get("location");
    if (loc && /^https?:\/\//.test(loc) && !/google\./.test(new URL(loc).hostname)) return loc;
    const html = await res.text();
    const m = html.match(/URL='?([^'">]+)/i) ?? html.match(/href="(https?:\/\/(?!www\.google)[^"]+)"/i);
    return m ? m[1].replace(/&amp;/g, "&") : link;
  } catch {
    return link;
  }
}

/** Real store address, only product pages (no category pages), and a photo for each. */
async function refine(products: Product[]): Promise<Product[]> {
  const out = await Promise.all(products.slice(0, 24).map(async (p) => {
    p.product_url = withAffiliate(await resolveLink(p.product_url));
    if (!safeExternalUrl(p.product_url) || !siteName(p.product_url) || !isProductPage(p.source, p.product_url)) return null;
    if (!p.image_url) p.image_url = await pagePhoto(p.product_url);
    return p;
  }));
  const kept = out.filter((p): p is Product => p !== null);
  lastSerpInfo.refine = { in: products.length, kept: kept.length, photos: kept.filter((p) => p.image_url).length,
    resolved: kept.filter((p) => !/google\./.test(p.product_url)).length };
  return kept;
}

/** Google Images limited to one store: every result is a product photo with its page. */
async function fromGoogleImages(q: string, site: string, categoryId: number | null, anyPage = false): Promise<Product[]> {
  const json = await serp({ engine: "google_images", q: `${q} site:${site}`, gl: "eg", hl: "en", google_domain: "google.com.eg" });
  if (!json) return [];
  // deno-lint-ignore no-explicit-any
  const imgs = (json.images_results ?? []) as any[];
  (lastSerpInfo.images ??= {} as Record<string, unknown>);
  (lastSerpInfo.images as Record<string, unknown>)[site] = imgs.length;
  const seen = new Set<string>();
  return imgs.map((r): Product | null => {
    const link = r.link as string | undefined;
    if (!link || !safeExternalUrl(link) || !r.title || seen.has(link)) return null;
    seen.add(link);
    const source = siteName(link);
    if (!matchesSite(link, site) || !source || (!anyPage && !isProductPage(source, link))) return null;
    const title = String(r.title).replace(/\s*[|\-–]\s*(noon|Jumia|dubizzle|OLX|B\.?TECH|2B).*$/i, "").trim();
    return {
      provider: "serpapi", source, title, price: findPrice(String(r.title)), currency: "EGP",
      image_url: (r.thumbnail ?? r.original ?? null) as string | null, product_url: withAffiliate(link),
      rating: null, reviews_count: null, category_id: categoryId, query: normalise(q),
    };
  }).filter((p): p is Product => p !== null).slice(0, 15);
}

/** Google results from Egyptian stores (GOOGLE_SITES, default noon + Dubizzle (OLX); each site = 1 search). */
async function fromGoogle(q: string, categoryId: number | null, ctx?: SearchCtx): Promise<Product[]> {
  const sites = await sitesFor(categoryId, ctx);
  lastSerpInfo.sites = sites;
  // GOOGLE_MODE=images (default): Google Images → every product has a photo.
  // GOOGLE_MODE=web: normal results (sometimes with a price, often without a photo).
  if ((Deno.env.get("GOOGLE_MODE") ?? "images") === "images") {
    const lists = await Promise.all(sites.map((site) => fromGoogleImages(q, site, categoryId)));
    return await fillPrices(lists.flat());
  }
  const lists = await Promise.all(sites.map((site) => fromGoogleSite(q, site, categoryId)));
  return await refine(lists.flat());
}

/** One bounded text-search fallback. Never turns a category page's snippet into a product price. */
async function webSearchLinks(q: string): Promise<Product[]> {
  const term = boatQuery(q) ? `${q} مراكب قوارب للبيع في مصر site:dubizzle.com.eg` : `${q} للبيع سعر في مصر`;
  const result = await serp({ engine: "google", q: term, gl: "eg", hl: "ar", google_domain: "google.com.eg" });
  const rows = (result?.organic_results ?? []) as Record<string, unknown>[];
  return uniqueLinks(rows.flatMap((r): Product[] => {
    const link = realLink(r);
    const title = String(r.title ?? "").trim();
    if (!link || !safeExternalUrl(link) || !siteName(link) || !relevantWebTitle(q, title)) return [];
    return [{ provider: "web-link", source: siteName(link)!, title, price: null, currency: "EGP",
      image_url: null, product_url: link, rating: null, reviews_count: null, category_id: null, query: null }];
  })).slice(0, 10);
}

/** Google Shopping (Serper): one search that returns many Egyptian stores with prices. */
async function fromShopping(q: string, categoryId: number | null): Promise<Product[]> {
  const json = await serper("shopping", q);
  // deno-lint-ignore no-explicit-any
  const items = (json?.shopping ?? []) as any[];
  const seen = new Set<string>();
  const out = items.map((r): Product | null => {
    const link = r.link as string | undefined;
    if (!link || !safeExternalUrl(link) || !r.title || seen.has(link)) return null;
    seen.add(link);
    const source = siteName(link) ?? (r.source ? String(r.source).slice(0, 40) : null);
    if (!source) return null;
    const price = typeof r.price === "number" ? r.price : findPrice(String(r.price ?? "")) ??
      (Number(String(r.price ?? "").replace(/[^\d.]/g, "")) || null);
    return {
      provider: "serpapi", source, title: String(r.title), price, currency: "EGP",
      image_url: r.imageUrl ?? null, product_url: withAffiliate(link), rating: num(r.rating),
      reviews_count: num(r.ratingCount), category_id: categoryId, query: normalise(q),
    };
  }).filter((p): p is Product => p !== null).slice(0, 20);
  lastSerpInfo.shopping = { in: items.length, kept: out.length, sources: [...new Set(out.map((p) => p.source))].slice(0, 15) };
  return out;
}

/** Visitor's country: the one the app sends (looked up from the connection), else the request's, else Egypt. */
function visitorCountry(req: Request, body: Record<string, unknown>): string {
  const ok = (c: string) => /^[A-Z]{2}$/.test(c) && c !== "XX" && c !== "T1";
  const b = String(body.country ?? "").toUpperCase();
  if (ok(b)) return b;
  const h = (req.headers.get("cf-ipcountry") ?? "").toUpperCase();
  return ok(h) ? h : "EG";
}

/** "1.299,00 €" / "$799.00" / "SAR 1,299" → { price, currency } */
function parseForeignPrice(raw: unknown): { price: number | null; currency: string } {
  if (typeof raw === "number") return { price: raw, currency: "" };
  const t = String(raw ?? "");
  const m = t.match(/\d[\d.,\s]*/);
  if (!m) return { price: null, currency: "" };
  let n = m[0].replace(/\s/g, "");
  const lastDot = n.lastIndexOf("."), lastComma = n.lastIndexOf(",");
  if (lastDot >= 0 && lastComma >= 0) {
    n = lastComma > lastDot ? n.replace(/\./g, "").replace(",", ".") : n.replace(/,/g, "");
  } else if (lastComma >= 0) {
    n = /,\d{3}$/.test(n) ? n.replace(/,/g, "") : n.replace(",", ".");
  } else if (/\.\d{3}$/.test(n) && (n.match(/\./g) ?? []).length >= 1 && n.length > 4) {
    n = n.replace(/\./g, "");
  }
  const price = Number(n);
  const currency = t.replace(m[0], "").replace(/[\s.,]/g, "").slice(0, 6);
  return { price: Number.isFinite(price) && price > 0 ? price : null, currency };
}

/** Google Shopping in the visitor's country (people outside Egypt). */
async function shoppingAbroad(q: string, cc: string, lang: string, categoryId: number | null): Promise<Product[]> {
  if (!SERPER_KEY) return [];
  try {
    const res = await fetch("https://google.serper.dev/shopping", {
      signal: AbortSignal.timeout(15000),
      method: "POST",
      headers: { "X-API-KEY": SERPER_KEY, "Content-Type": "application/json" },
      body: JSON.stringify({ q, gl: cc.toLowerCase(), hl: lang === "ar" ? "ar" : "en", num: 20 }),
    });
    if (!res.ok) return [];
    const json = await res.json();
    // deno-lint-ignore no-explicit-any
    const items = (json?.shopping ?? []) as any[];
    const seen = new Set<string>();
    return items.map((r): Product | null => {
      const link = r.link as string | undefined;
      if (!link || !safeExternalUrl(link) || !r.title || seen.has(link)) return null;
      seen.add(link);
      const { price, currency } = parseForeignPrice(r.price);
      return {
        provider: "serper", source: String(r.source ?? siteName(link) ?? "").slice(0, 40) || "Store",
        title: String(r.title).slice(0, 200), price, currency: currency || cc,
        image_url: r.imageUrl ?? null, product_url: withAffiliate(link), rating: num(r.rating),
        reviews_count: num(r.ratingCount), category_id: categoryId, query: normalise(q),
      };
    }).filter((p): p is Product => p !== null).slice(0, 20);
  } catch {
    return [];
  }
}

/** Store search for people outside Egypt: their country's Google Shopping, kept apart from Egyptian results. */
async function searchAbroad(req: Request, body: Record<string, unknown>, cc: string, q: string,
                            categoryId: number | null, browse: boolean) {
  let sq = q;
  if (categoryId) {
    const names = await categoryNames(categoryId);
    const name = names[0] ?? "";
    sq = browse ? name : `${q} ${name}`.trim();
  }
  sq = normalise(sq);
  if (sq.length < 2) return { products: [], live: false, country: cc };
  const key = `abroad:${cc}:${sq}`;
  let live = false;
  let allowed: string = body.live === true ? await canUseOutsideApi(key, browse ? 720 : CACHE_HOURS) : "cached";
  let userLimit = false;
  if (allowed === "ok" && !(await userMaySearch(req, body))) {
    allowed = "limit";
    userLimit = true;
  }
  if (allowed === "ok") {
    const found = await shoppingAbroad(sq, cc, String(body.lang ?? "en"), categoryId);
    if (found.length) {
      const { error } = await supabase.from("external_products")
        .upsert(uniqueLinks(found).map((p) => ({ ...p, provider: `serper:${key}`, updated_at: new Date().toISOString() })),
          { onConflict: "provider,product_url" });
      if (error) console.error(error.message);
    }
    await supabase.from("external_search_cache")
      .upsert({ query: key, fetched_at: new Date().toISOString(), results: found.length });
    live = true;
  }
  const { data } = await supabase.from("external_products").select(SELECT)
    .eq("provider", `serper:${key}`).order("updated_at", { ascending: false }).limit(60);
  return {
    products: data ?? [], live, limited: allowed === "limit", country: cc,
    ...(allowed === "limit" ? { limit_reason: userLimit ? "user" : "daily", user_limit: lastLimit } : {}),
  };
}

/** Searches every enabled source at once (SERPAPI_SOURCES, default "amazon,google"). */
async function fromSerpApi(q: string, categoryId: number | null, ctx?: SearchCtx): Promise<Product[]> {
  const sources = (Deno.env.get("SERPAPI_SOURCES") ?? "amazon,google").split(",").map((s) => s.trim());
  lastSerpInfo = { sources, cars: ctx?.cars ?? false, parts: ctx?.parts ?? false };
  // Amazon only has toy cars for car searches; keep it for spare parts.
  const amazon = sources.includes("amazon") && !(ctx?.cars && !ctx.parts) && ctx?.special?.amazon !== false;
  const lists = await Promise.all([
    amazon ? fromAmazon(q, categoryId) : Promise.resolve([]),
    sources.includes("google") ? fromGoogle(q, categoryId, ctx) : Promise.resolve([]),
    !categoryId && SERPER_KEY && (Deno.env.get("SHOPPING") ?? "off") === "on" ? fromShopping(q, categoryId) : Promise.resolve([]),
  ]);
  const all = ctx ? noToys(lists.flat(), ctx) : lists.flat();
  // SHEIN shows Gulf prices (SAR/AED), not pounds.
  for (const p of all) if (/shein\.com/.test(p.product_url)) p.price = null;
  lastSerpInfo.count = all.length;
  return all;
}

// ---------------------------------------------------------------- deals

/** Offers from deal/coupon and supermarket sites (DEALS_SITES, default Waffarha + Carrefour). Cached 3 days. */
async function searchDeals(q: string, wantLive: boolean, force = false, country = "EG") {
  const key = `deals:${q}`;
  const allowed = force ? "ok" : wantLive ? await canUseOutsideApi(key, 72) : "cached";
  if (allowed === "ok") {
    const sites = (Deno.env.get("DEALS_SITES") ?? "waffarha.com,carrefouregypt.com,hyperone.com.eg,talabat.com").split(",").map((d) => d.trim()).filter(Boolean);
    const lists = await Promise.all(sites.map((site) => fromGoogleImages(q, site, null, true)));
    const found = (await fillPrices(lists.flat())).map((p) => ({ ...p, query: key }));
    if (found.length) {
      await supabase.from("external_products").upsert(uniqueLinks(found).map(p => ({ ...p, provider: `serpapi:${key}`, updated_at: new Date().toISOString() })), { onConflict: "provider,product_url" });
      // Only remember searches that found something, so empty ones can be retried.
      await supabase.from("external_search_cache").upsert({ query: key, fetched_at: new Date().toISOString(), results: found.length });
    }
  }
  // Saved offers (free): this search, or any saved offer whose title has the words.
  // Nothing matches → the latest offers, so the page is never empty.
  const safe = q.replace(/[^\p{L}\p{N}\s-]/gu, " ").trim().replace(/\s+/g, " ");
  if (!safe) return { products: [], limited: allowed === "limit" };
  const now = new Date().toISOString();
  const { data: sources, error: sourceError } = await supabase.from("auto_deal_sources").select("id").eq("enabled", true).eq("configured", true);
  // Keep manual/cached search working if the new migration is still deploying.
  const enabled = sourceError ? [] : (sources ?? []).map(s => "auto-deals:" + s.id);
  const base = () => supabase.from("external_products").select("*").like("query", "deals:%")
    .not("provider", "like", "auto-deals:%").order("updated_at", { ascending: false }).limit(60);
  const generic = q === "عروض" || q === "offers" || q === "deals";
  let { data, error } = await (generic ? base() : base().or(`query.eq."${key.replace(/"/g, " ")}",title.ilike."%${safe}%"`));
  if (error) throw error;
  let imported: typeof data = [];
  if (enabled.length) {
    let req = supabase.from("external_products").select("*").in("provider", enabled)
      .gt("expires_at", now).gt("verified_until", now).order("updated_at", { ascending: false }).limit(60);
    req = req.or("provider.neq.auto-deals:offers_sheet,currency.eq."+(currencies[country]??"NONE"));
    if (!generic) req = req.ilike("title", `%${safe}%`);
    const result = await req;
    if (result.error) throw result.error;
    imported = result.data;
  }
  let list = [...(imported ?? []), ...(data ?? [])];
  // The sheet's offers for other countries: shown under "Other countries".
  let others: typeof data = [];
  // Outside Egypt, the Egyptian deal sites (Waffarha, Talabat, Carrefour EG…) and EGP prices go to "Other
  // countries"; the visitor's own list keeps only offers in their currency.
  if (country !== "EG") {
    const cur = currencies[country] ?? "NONE";
    others = list.filter((p) => p.currency !== cur);
    list = list.filter((p) => p.currency === cur);
  }
  if (enabled.includes("auto-deals:offers_sheet")) {
    let req = supabase.from("external_products").select("*").eq("provider", "auto-deals:offers_sheet")
      .neq("currency", currencies[country] ?? "NONE").gt("expires_at", now).gt("verified_until", now)
      .order("updated_at", { ascending: false }).limit(60);
    if (!generic) req = req.ilike("title", `%${safe}%`);
    const r = await req;
    if (!r.error) others = [...(r.data ?? []), ...others];
  }
  const existing = await existingMirrorPaths();
  // Real photos first, but NEVER hide an offer because its photo is missing:
  // every offer stays in the list, photo-less ones simply rank after the rest.
  // deno-lint-ignore no-explicit-any
  const rank = (rows: any[]) => {
    // Carrefour's CDN answers bots with an HTML stub, so an unmirrored
    // mafrservices photo still renders as a placeholder in the browser.
    const usable = (p: any) => p.image_url && !brokenMirror(p.image_url, existing) &&
      !/cdn\.mafrservices\.com/.test(p.image_url);
    const good = rows.filter(usable);
    const bad = rows.filter((p) => !usable(p));
    return [...good, ...bad];
  };
  const ranked = rank(cleanOffers(uniqueLinks(list.filter(p => safeExternalUrl(p.product_url)))));
  return { products: ranked.slice(0, 60).map((p) => ({ ...p, product_url: p.provider==="auto-deals:offers_sheet" ? p.product_url : withAffiliate(p.product_url) })),
    others: rank((others ?? []).filter(p => safeExternalUrl(p.product_url))), limited: allowed === "limit" };
}

/** Offers list: no "Untitled" / empty titles, and one card per title (same offer from several pages). */
// deno-lint-ignore no-explicit-any
function cleanOffers<T extends { title?: any; source?: any; price?: any; currency?: any }>(list: T[]): T[] {
  const seen = new Set<string>();
  return list.filter((p) => {
    const t = String(p.title ?? "").trim();
    if (t.length < 4 || /^(untitled|no title|null|undefined|home|الرئيسية)$/i.test(t)) return false;
    const key = [t.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim(), p.source, p.price, p.currency].join("|");
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

// ---------------------------------------------------------------- lessons

const COURSE_SITES = ["udemy.com/course", "coursera.org/learn", "edraak.org", "almentor.net", "maharatech.gov.eg", "khanacademy.org"];

/** YouTube explanations + courses for a subject ("فيزياء تالتة ثانوي", "excel"). Saved like offers. */
async function searchLessons(q: string, wantLive: boolean) {
  const key = `lessons:${q}`;
  const lookupKey = `lessons:v2:${q}`;
  const allowed = wantLive ? await canUseOutsideApi(lookupKey, 168) : "cached";
  if (allowed === "ok") {
    const [videos, ...courses] = await Promise.all([
      serper("videos", /شرح|درس|كورس|course|tutorial/i.test(q) ? q : `شرح ${q}`),
      ...COURSE_SITES.map((site) => fromGoogleSite(q, site, null)),
    ]);
    // deno-lint-ignore no-explicit-any
    const vids: Product[] = ((videos?.videos ?? []) as any[])
      .filter((v) => v.link && v.title && youtubeVideo(v.link))
      .slice(0, 12)
      .map((v) => ({
        provider: "serpapi", source: `YouTube${v.channel ? " · " + String(v.channel).slice(0, 30) : ""}`,
        title: String(v.title), price: null, currency: "EGP", image_url: v.imageUrl ?? null,
        product_url: String(v.link), rating: null, reviews_count: null, category_id: null, query: key,
      }));
    const found = [...vids, ...courses.flat().filter(p => COURSE_SITES.some(site => matchesSite(p.product_url, site)) && coursePage(p.product_url)).map((p) => ({ ...p, price: null, query: key }))];
    if (found.length) {
      const { error } = await supabase.from("external_products").upsert(uniqueLinks(found).map(p => ({ ...p, provider: `serpapi:${key}`, updated_at: new Date().toISOString() })), { onConflict: "provider,product_url" });
      if (error) throw error;
    }
    await supabase.from("external_search_cache").upsert({ query: lookupKey, fetched_at: new Date().toISOString(), results: uniqueLinks(found).length });
  }
  const safe = q.replace(/[^\p{L}\p{N}\s-]/gu, " ").trim().replace(/\s+/g, " ");
  if (!safe) return { products: [], limited: allowed === "limit" };
  const base = () => supabase.from("external_products").select("*").like("query", "lessons:%")
    .order("updated_at", { ascending: false }).limit(40);
  let { data, error } = await base().or(`query.eq."${key.replace(/"/g, " ")}",title.ilike."%${safe}%"`);
  if (error) throw error;
  if (!data?.length && q === "شرح دروس" && !wantLive) ({ data, error } = await base());
  if (error) throw error;
  return { products: uniqueLinks((data ?? []).filter(p => p.source.startsWith("YouTube") ? youtubeVideo(p.product_url) : (COURSE_SITES.some(site => matchesSite(p.product_url, site)) && coursePage(p.product_url)))), limited: allowed === "limit" };
}

// ---------------------------------------------------------------- jobs

type Job = { url: string; title: string; company: string | null; location: string | null; via: string | null;
  posted: string | null; job_type: string | null; logo: string | null; query: string };

/** Google Jobs (collects LinkedIn, Wuzzuf, Bayt, Indeed... in Egypt). Falls back to Wuzzuf pages. */
/** Job sites searched through Google (Serper): site filter + display name. Each = 1 search. */
const JOB_SITES: { site: string; name: string; page: RegExp }[] = [
  { site: "wuzzuf.net/jobs/p", name: "Wuzzuf", page: /wuzzuf\.net\/jobs\/p\// },
  { site: "linkedin.com/jobs/view", name: "LinkedIn", page: /linkedin\.com\/jobs\/view\// },
  { site: "bayt.com/en/egypt/jobs", name: "Bayt", page: /bayt\.com\/.*jobs\/[^/?]*\d{5,}/ },
  { site: "forasna.com", name: "Forasna", page: /forasna\.com\/(a3lan-wazifa|job|wazifa)/ },
  { site: "eg.indeed.com/viewjob", name: "Indeed", page: /indeed\.com\/(viewjob|rc\/clk|m\/viewjob)/ },
  { site: "tanqeeb.com", name: "Tanqeeb", page: /tanqeeb\.com\/.*(jobs?|وظيفة)\/.+/ },
  { site: "jobzella.com", name: "Jobzella", page: /jobzella\.com\/.*jobs?\/.+/ },
];

/** "Accountant Job in Cairo, Egypt - Company - Wuzzuf" → title / company / location (best effort). */
function parseJobTitle(raw: string, siteName: string) {
  const parts = raw.split(/\s+[-|–]\s+/).map((x) => x.trim()).filter(Boolean)
    .filter((x) => !new RegExp(`^(${siteName}|wuzzuf|linkedin|bayt(\\.com)?|indeed|forasna|tanqeeb)`, "i").test(x));
  let title = parts[0] ?? raw;
  let location: string | null = null;
  const m = title.match(/^(.+?)\s+(?:Jobs?|وظيفة|وظائف)?\s*(?:in|في)\s+(.+)$/i);
  if (m) {
    title = m[1].replace(/\s+Jobs?$/i, "");
    location = m[2];
  }
  const company = parts.find((x, i) => i > 0 && !/egypt|مصر|cairo|القاهرة|giza|alex/i.test(x)) ?? null;
  if (!location) location = parts.find((x, i) => i > 0 && /egypt|مصر|cairo|القاهرة|giza|الجيزة|alex/i.test(x)) ?? null;
  return { title: title.slice(0, 140), company: company?.slice(0, 80) ?? null, location: location?.slice(0, 80) ?? null };
}

async function fromJobSite(q: string, js: { site: string; name: string; page: RegExp }): Promise<Job[]> {
  const g = await serp({ engine: "google", q: `${q} site:${js.site}`, gl: "eg", hl: "en", google_domain: "google.com.eg" });
  // deno-lint-ignore no-explicit-any
  return ((g?.organic_results ?? []) as any[]).map((r): Job | null => {
    const url = realLink(r) ?? r.link;
    if (!url || !r.title || !js.page.test(url)) return null;
    const p = parseJobTitle(String(r.title), js.name);
    return {
      url, title: p.title, company: p.company, location: p.location, via: js.name, posted: null, job_type: null,
      logo: (r.thumbnail as string) ?? null, query: q,
    };
  }).filter((j): j is Job => j !== null);
}

/** Jobs from Google Jobs (SerpApi, when it has searches) and from Egypt's job sites, all at once. */
async function fetchJobs(q: string): Promise<Job[]> {
  const search = q === "jobs" ? "jobs Egypt" : q;
  const googleJobs = (async (): Promise<Job[]> => {
    if (!SERPAPI_KEY) return [];
    const json = await serpApi({ engine: "google_jobs", q: search, location: "Egypt", gl: "eg", hl: "en" });
    // deno-lint-ignore no-explicit-any
    return ((json?.jobs_results ?? []) as any[]).map((j): Job | null => {
      const url = j.apply_options?.[0]?.link ?? j.share_link;
      if (!url || !j.title) return null;
      return {
        url, title: String(j.title), company: j.company_name ?? null, location: j.location ?? null,
        via: (j.via ?? "").replace(/^via\s+/i, "") || null,
        posted: j.detected_extensions?.posted_at ?? null, job_type: j.detected_extensions?.schedule_type ?? null,
        logo: j.thumbnail ?? null, query: q,
      };
    }).filter((j): j is Job => j !== null);
  })();
  const lists = await Promise.all([googleJobs, ...JOB_SITES.map((js) => fromJobSite(search, js))]);
  // Mix the sources so one site doesn't fill the whole list; drop duplicate links.
  const seen = new Set<string>();
  const out: Job[] = [];
  for (let i = 0; i < 30; i++) {
    for (const l of lists) {
      const j = l[i];
      if (j && !seen.has(j.url)) {
        seen.add(j.url);
        out.push(j);
      }
    }
  }
  lastSerpInfo.jobs = Object.fromEntries(["google_jobs", ...JOB_SITES.map((j) => j.name)].map((n, i) => [n, lists[i].length]));
  return out;
}

async function searchJobs(q: string, wantLive: boolean, userOk: () => Promise<boolean> = async () => true) {
  const key = `jobs:${q}`;
  let live = false;
  let allowed = wantLive ? await canUseOutsideApi(key, 24) : "cached";
  if (allowed === "ok" && !(await userOk())) allowed = "limit";
  if (allowed === "ok") {
    const found = await fetchJobs(q);
    if (found.length) {
      await supabase.from("external_jobs").upsert(
        found.map((j) => ({ ...j, updated_at: new Date().toISOString() })), { onConflict: "url" });
      await supabase.from("external_search_cache").upsert({ query: key, fetched_at: new Date().toISOString(), results: found.length });
    }
    live = true;
  }
  let req = supabase.from("external_jobs").select("id, url, title, company, location, via, posted, job_type, logo, updated_at")
    .order("updated_at", { ascending: false }).limit(300);
  if (q !== "jobs") {
    const safe = q.replace(/[,()%*\\"]/g, " ");
    const remote = /شغل من البيت|من البيت|عن بعد|اونلاين|أونلاين|remote|online|work from home/i.test(q) ? ",query.eq.feed:remote" : "";
    req = req.or(`query.eq."${safe}",title.ilike."%${safe}%",company.ilike."%${safe}%"${remote}`);
  }
  const { data, error } = await req;
  if (error) throw error;
  return { jobs: (data ?? []).filter(j => safeExternalUrl(j.url)), live, limited: allowed === "limit" };
}

/** "ok" = call the outside API; "cached" = fresh results already saved; "limit" = daily cap reached. */
async function canUseOutsideApi(q: string, cacheHours: number): Promise<"ok" | "cached" | "limit" | "off"> {
  if (!SERPAPI_KEY && !SERPER_KEY) return "off";
  const { data: cached } = await supabase.from("external_search_cache")
    .select("fetched_at,results").eq("query", q).maybeSingle();
  if (cached && Date.now() - new Date(cached.fetched_at).getTime() < (cached.results === 0 ? 1 : cacheHours) * 3600_000) {
    return "cached"; // fresh enough
  }
  const since = new Date(Date.now() - 24 * 3600_000).toISOString();
  const { count, error } = await supabase.from("external_search_cache")
    .select("query", { count: "exact", head: true }).gte("fetched_at", since);
  return !error && count !== null && count < DAILY_LIMIT ? "ok" : "limit";
}

/** The caller's IP as seen by Supabase's edge (a client can't fake cf-connecting-ip). */
function clientIp(req: Request): string {
  return (req.headers.get("cf-connecting-ip") ?? req.headers.get("x-real-ip") ??
    (req.headers.get("x-forwarded-for") ?? "").split(",")[0]).trim() || "unknown";
}

/** The logged-in account, or null. */
async function accountId(req: Request): Promise<string | null> {
  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (token.split(".").length !== 3) return null;
  const { data } = await supabase.auth.getUser(token).catch(() => ({ data: { user: null } }));
  return data?.user?.id ?? null;
}

async function take(key: string, limit: number): Promise<boolean> {
  const { data, error } = await supabase.rpc("take_search_quota", { p_key: key, p_limit: limit });
  if (error) {
    console.error("quota check failed", error.message);
    return false; // Fail closed for paid searches.
  }
  return data === true;
}

let lastLimit = USER_DAILY_LIMIT;
// Guests behind the same mobile network share an IP, so the IP gets more room than one device.
const GUEST_IP_LIMIT = Number(Deno.env.get("GUEST_IP_LIMIT") ?? "20");

/**
 * One more new online search for this person today?
 * Logged in: USER_DAILY_LIMIT per account. Guests: GUEST_DAILY_LIMIT per device AND GUEST_IP_LIMIT per IP
 * (the device id comes from the app and could be faked, the IP can't).
 */
async function userMaySearch(req: Request, body: Record<string, unknown>): Promise<boolean> {
  const user = await accountId(req);
  if (user) {
    // The admin can give one person more (or fewer) searches a day: public.user_limits.searches_per_day.
    const { data: own } = await supabase.from("user_limits").select("searches_per_day").eq("user_id", user).maybeSingle();
    const limit = typeof own?.searches_per_day === "number" ? own.searches_per_day : USER_DAILY_LIMIT;
    lastLimit = limit;
    return limit <= 0 && own?.searches_per_day == null ? true : limit > 0 && await take(`u:${user}`, limit);
  }
  lastLimit = GUEST_DAILY_LIMIT;
  if (GUEST_DAILY_LIMIT <= 0) return true;
  if (!(await take(`ip:${clientIp(req)}`, GUEST_IP_LIMIT))) return false;
  const device = String(body.device ?? "").replace(/[^A-Za-z0-9_-]/g, "").slice(0, 64);
  return device ? await take(`d:${device}`, GUEST_DAILY_LIMIT) : true;
}

// ---------- Per-IP rate limit (every call, cached or not) ----------
const RATE_PER_MINUTE = Number(Deno.env.get("RATE_PER_MINUTE") ?? "20");

async function rateOk(req: Request): Promise<boolean> {
  if (RATE_PER_MINUTE <= 0) return true;
  const secret = Deno.env.get("NOTIFY_SECRET") ?? "";
  if (secret && req.headers.get("x-notify-secret") === secret) return true; // our own scheduled jobs
  const { data, error } = await supabase.rpc("take_rate", { p_key: `gs:${clientIp(req)}`, p_limit: RATE_PER_MINUTE, p_seconds: 60 });
  if (error) { console.error("rate check failed", error.message); return true; } // the paid part has its own caps
  return data === true;
}

// ---------- Store photos are copied to our own storage ----------
// Google thumbnails and some store CDNs expire or refuse other sites, which shows as empty boxes.
// After answering, the photos of the returned products are copied to listing-images/ext/ and the
// rows point at our copy from then on.
const OUR_IMAGES = `${Deno.env.get("SUPABASE_URL")}/storage/v1/object/public/listing-images/`;

async function sha1(text: string): Promise<string> {
  const d = await crypto.subtle.digest("SHA-1", new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** Paths of mirrored photos that really exist in storage (cached 10 min). */
let mirrorPathsCache: { at: number; paths: Set<string> } | null = null;
async function mirrorOne(src: string): Promise<boolean> {
  try {
    const r = await fetch(src, {
      signal: AbortSignal.timeout(6000),
      headers: {
        "User-Agent": "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36",
        "Accept": "image/avif,image/webp,image/*",
      },
    });
    const type = (r.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase();
    if (!r.ok || !/^image\/(jpeg|png|webp|gif|avif)$/.test(type)) { await r.body?.cancel(); return false; }
    const buf = new Uint8Array(await r.arrayBuffer());
    if (buf.length < 200 || buf.length > 2_500_000) return false;
    const path = `ext/${await sha1(src)}.${type.split("/")[1].replace("jpeg", "jpg")}`;
    const up = await supabase.storage.from("listing-images").upload(path, buf, { contentType: type, upsert: true, cacheControl: "2592000" });
    if (up.error) { console.error("mirror upload", up.error.message); return false; }
    // Never point rows at a copy that is not actually readable: rows once
    // pointed at ext/ objects that do not exist, so every card showed the
    // placeholder and the original store URL was lost.
    const check = await fetch(OUR_IMAGES + path, { method: "HEAD", signal: AbortSignal.timeout(4000) });
    await check.body?.cancel();
    if (!check.ok) { console.error("mirror verify", path, check.status); return false; }
    mirrorPathsCache = null;
    await supabase.from("external_products").update({ image_url: OUR_IMAGES + path }).eq("image_url", src);
    return true;
  } catch (_) { return false; /* slow or blocked: keep the store URL */ }
}

async function existingMirrorPaths(): Promise<Set<string> | null> {
  if (mirrorPathsCache && Date.now() - mirrorPathsCache.at < 600_000) return mirrorPathsCache.paths;
  try {
    const paths = new Set<string>();
    for (let offset = 0; offset < 5000; offset += 1000) {
      const { data, error } = await supabase.storage.from("listing-images")
        .list("ext", { limit: 1000, offset });
      if (error) return null;
      for (const o of data ?? []) if (o.id) paths.add("ext/" + o.name);
      if (!data || data.length < 1000) break;
    }
    mirrorPathsCache = { at: Date.now(), paths };
    return paths;
  } catch { return null; }
}

/** True when a row points at a mirrored copy that is missing from storage. */
function brokenMirror(imageUrl: unknown, existing: Set<string> | null): boolean {
  if (!existing || typeof imageUrl !== "string" || !imageUrl.startsWith(OUR_IMAGES + "ext/")) return false;
  return !existing.has(imageUrl.slice(OUR_IMAGES.length).split("?")[0]);
}

/**
 * Repair store offers whose photo points at a missing mirrored copy: read the
 * real photo from the product page (og:image/JSON-LD), store it, and mirror it
 * (verified). Offers whose page gives no photo get image_url cleared so they
 * rank last instead of showing a broken card first. Bounded and throttled;
 * no paid search quota is used.
 */
async function repairBrokenDealImages(limit = 24): Promise<{ repaired: number; cleared: number; checked: number; sample: unknown[] }> {
  const out: { repaired: number; cleared: number; checked: number; sample: unknown[] } =
    { repaired: 0, cleared: 0, checked: 0, sample: [] };
  const existing = await existingMirrorPaths();
  if (!existing) return out;
  const { data } = await supabase.from("external_products")
    .select("id, product_url, image_url")
    .like("query", "deals:%").like("image_url", OUR_IMAGES + "ext/%")
    .order("updated_at", { ascending: false }).limit(300);
  const broken = (data ?? []).filter((r: { image_url: string }) => brokenMirror(r.image_url, existing));
  const byPage = new Map<string, number[]>();
  for (const r of broken) {
    const ids = byPage.get(r.product_url) ?? [];
    ids.push(r.id);
    byPage.set(r.product_url, ids);
  }
  const pages = [...byPage.entries()].slice(0, limit);
  out.checked = pages.length;
  for (let i = 0; i < pages.length; i += 6) {
    await Promise.allSettled(pages.slice(i, i + 6).map(async ([page, ids]) => {
      const photo = await pagePhoto(page);
      const upd = await supabase.from("external_products")
        .update({ image_url: photo }).in("id", ids).select("id");
      if (out.sample.length < 6) {
        let host = "";
        try { host = new URL(page).hostname; } catch { /* ignore */ }
        out.sample.push({ host, photo: !!photo, rows: upd.data?.length ?? 0,
          error: upd.error?.message ?? null });
      }
      if (photo) {
        await mirrorOne(photo);
        out.repaired += upd.data?.length ?? 0;
      } else {
        out.cleared += upd.data?.length ?? 0;
      }
    }));
  }
  return out;
}

/** Piggyback repair on deals traffic, at most once every 90 seconds. */
async function maybeRepairDealImages(): Promise<void> {
  try {
    const { data } = await supabase.from("external_search_cache")
      .select("fetched_at").eq("query", "repair:deal_images").maybeSingle();
    if (data && Date.now() - new Date(data.fetched_at).getTime() < 90_000) return;
    await supabase.from("external_search_cache").upsert(
      { query: "repair:deal_images", fetched_at: new Date().toISOString(), results: 0 });
    const r = await repairBrokenDealImages(24);
    await supabase.from("external_search_cache").upsert(
      { query: "repair:deal_images", fetched_at: new Date().toISOString(), results: r.repaired });
  } catch (_) { /* repair is best effort */ }
}

/** Store-offer photos (feeds, sheet, Waffarha…) that still point at the store: copy them to our storage. */
async function mirrorRecentImages(limit: number): Promise<number> {
  const since = new Date(Date.now() - 3 * 86400000).toISOString();
  const { data } = await supabase.from("external_products").select("image_url")
    .gte("updated_at", since).like("image_url", "https://%").not("image_url", "like", `${OUR_IMAGES}%`)
    .order("updated_at", { ascending: false }).limit(limit * 3);
  const todo = [...new Set((data ?? []).map((r: { image_url: string }) => r.image_url))].slice(0, limit);
  for (let i = 0; i < todo.length; i += 6) await Promise.allSettled(todo.slice(i, i + 6).map(mirrorOne));
  return todo.length;
}

function mirrorImages(products: unknown): void {
  if (!Array.isArray(products)) return;
  const todo = [...new Set(products.map((p) => String((p as Record<string, unknown>)?.image_url ?? ""))
    .filter((u) => u.startsWith("https://") && !u.startsWith(OUR_IMAGES)))].slice(0, 24);
  if (!todo.length) return;
  const job = (async () => {
    for (let i = 0; i < todo.length; i += 6) await Promise.allSettled(todo.slice(i, i + 6).map(mirrorOne));
  })();
  // deno-lint-ignore no-explicit-any
  const rt = (globalThis as any).EdgeRuntime;
  if (rt?.waitUntil) rt.waitUntil(job);
}

Deno.serve(withCors(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (!(await rateOk(req))) {
    return Response.json({ products: [], error: "rate_limited" }, { status: 429, headers: { ...cors, "Retry-After": "60" } });
  }
  const res = await handle(req);
  if (res.ok) {
    try {
      const products = (await res.clone().json())?.products;
      mirrorImages(products);
      // Self-heal offers pointing at missing mirrored photos (throttled).
      if (Array.isArray(products) && products.some((p: { query?: string }) => String(p?.query ?? "").startsWith("deals:"))) {
        const job = maybeRepairDealImages();
        // deno-lint-ignore no-explicit-any
        const rt = (globalThis as any).EdgeRuntime;
        if (rt?.waitUntil) rt.waitUntil(job); else await job;
      }
    } catch (_) { /* not json */ }
  }
  return res;
}));

async function handle(req: Request): Promise<Response> {
  try {
    const body = await req.json().catch(() => ({}));
    const q = normalise(String(body.q ?? ""));
    const categoryId = body.category_id == null ? null : Number(body.category_id);
    if (categoryId !== null && (!Number.isSafeInteger(categoryId) || categoryId <= 0)) {
      return Response.json({ products: [], error: "invalid category" }, { status: 400, headers: cors });
    }
    // Refresh on demand (pull to refresh / "refresh" button) instead of on a timer. Anyone may ask,
    // but each section refreshes from its sources at most once per cooldown; otherwise saved data is used.
    if (body.kind === "materials_pull") {
      const key = "pull:materials_pull", cool = 360;
      const { data: last } = await supabase.from("external_search_cache").select("fetched_at").eq("query", key).maybeSingle();
      if (last && Date.now() - new Date(last.fetched_at).getTime() < cool * 60_000) {
        return Response.json({ refreshed: false }, { headers: cors });
      }
      await supabase.from("external_search_cache").upsert({ query: key, fetched_at: new Date().toISOString(), results: 0 });
      const r = await refreshMaterials(supabase).catch((e) => ({ materials: 0, why: String(e).slice(0, 120) }));
      // Nothing found: let the next pull try again instead of waiting 6 hours.
      if (!r.materials) await supabase.from("external_search_cache").delete().eq("query", key);
      return Response.json({ refreshed: true, ...r }, { headers: cors });
    }
    // Same, called from the database (first fill / admin), protected by the internal secret.
    if (body.kind === "materials_auto") {
      const secret = Deno.env.get("NOTIFY_SECRET") ?? "";
      if (!secret || req.headers.get("x-notify-secret") !== secret) {
        return Response.json({ error: "forbidden" }, { status: 403, headers: cors });
      }
      return Response.json(await refreshMaterials(supabase).catch((e) => ({ materials: 0, why: String(e).slice(0, 120) })), { headers: cors });
    }
    if (body.kind === "news_pull" || body.kind === "deals_pull" || body.kind === "jobs_pull") {
      const cool = { news_pull: 20, deals_pull: 180, jobs_pull: 720 }[body.kind as string] as number; // minutes
      const key = `pull:${body.kind}`;
      const { data: last } = await supabase.from("external_search_cache").select("fetched_at").eq("query", key).maybeSingle();
      if (last && Date.now() - new Date(last.fetched_at).getTime() < cool * 60_000) {
        return Response.json({ refreshed: false, next_in_min: Math.ceil(cool - (Date.now() - new Date(last.fetched_at).getTime()) / 60_000) }, { headers: cors });
      }
      await supabase.from("external_search_cache").upsert({ query: key, fetched_at: new Date().toISOString(), results: 0 });
      if (body.kind === "news_pull") {
        const gold = await refreshGold(supabase).catch(() => ({}));
        const news = await refreshNews(supabase).catch(() => ({}));
        return Response.json({ refreshed: true, ...gold, news }, { headers: cors });
      }
      const job = body.kind === "jobs_pull"
        ? refreshJobs(supabase, SERPER_KEY, 8)
        : (async () => {
          await refreshAutoDeals(supabase, Deno.env.get("DEALS_PUBLIC_FEEDS") ?? "[]").catch(() => null);
          await refreshSheet(supabase).catch(() => null);
          await refreshAdmitadCoupons(supabase).catch(() => null);
          await refreshAwinCoupons(supabase).catch(() => null);
          await mirrorRecentImages(60).catch(() => 0);
          await repairBrokenDealImages(24).catch(() => null);
        })();
      // Long work keeps running after we answer; the app reloads saved data.
      // deno-lint-ignore no-explicit-any
      const rt = (globalThis as any).EdgeRuntime;
      if (rt?.waitUntil) rt.waitUntil(job); else await job;
      return Response.json({ refreshed: true, started: true }, { headers: cors });
    }
    // Jobs: remote job APIs + popular job searches in rotation, every 6 hours (pg_cron).
    if (body.kind === "jobs_auto") {
      const secret = Deno.env.get("NOTIFY_SECRET") ?? "";
      if (!secret || req.headers.get("x-notify-secret") !== secret) {
        return Response.json({ error: "forbidden" }, { status: 403, headers: cors });
      }
      return Response.json(await refreshJobs(supabase, SERPER_KEY, Number(body.batch ?? 8)), { headers: cors });
    }
    // News headlines + gold prices every 30 minutes (pg_cron), protected by the internal secret.
    if (body.kind === "news_auto") {
      const secret = Deno.env.get("NOTIFY_SECRET") ?? "";
      if (!secret || req.headers.get("x-notify-secret") !== secret) {
        return Response.json({ error: "forbidden" }, { status: 403, headers: cors });
      }
      const gold = await refreshGold(supabase).catch((e) => ({ gold: "error: " + String(e).slice(0, 80) }));
      const news = body.gold_only ? {} : await refreshNews(supabase);
      return Response.json({ ...gold, news }, { headers: cors });
    }
    // Free six-hour merchant feed sync, protected by the existing internal secret.
    if (body.kind === "deals_auto" || body.kind === "sheet_auto") {
      const secret = Deno.env.get("NOTIFY_SECRET") ?? "";
      if (!secret || req.headers.get("x-notify-secret") !== secret) {
        return Response.json({ error: "forbidden" }, { status: 403, headers: cors });
      }
      if (body.kind === "sheet_auto") return Response.json({sheet:await refreshSheet(supabase)});
      const feeds = await refreshAutoDeals(supabase, Deno.env.get("DEALS_PUBLIC_FEEDS") ?? "[]");
      const mirrored = await mirrorRecentImages(60).catch(() => 0);
      const repaired = await repairBrokenDealImages(24).catch(() => null);
      const coupons = await refreshAdmitadCoupons(supabase).catch((e) => ({ admitad: "error: " + String(e).slice(0, 80) }));
      const awin = await refreshAwinCoupons(supabase).catch(() => ({ awin: "sync failed" }));
      return Response.json({ ...feeds, ...coupons, ...awin, mirrored, repaired }, { headers: cors });
    }
    // Weekly refresh (pg_cron) of the quick offer searches so the Offers tab is never empty.
    // Outside the daily user limit; protected by NOTIFY_SECRET.
    if (body.kind === "deals_warm") {
      const secret = Deno.env.get("NOTIFY_SECRET") ?? "";
      if (!secret || req.headers.get("x-notify-secret") !== secret) {
        return Response.json({ error: "forbidden" }, { status: 403, headers: cors });
      }
      const qs: string[] = Array.isArray(body.queries) && body.queries.length
        ? body.queries.map((x: unknown) => normalise(String(x))).filter(Boolean).slice(0, 12)
        : ["عروض", "سوبر ماركت", "مطاعم", "جيم", "صالونات وسبا", "سفر وفنادق"];
      const counts: Record<string, number> = {};
      for (const one of qs) counts[one] = (await searchDeals(one, true, true)).products.length;
      return Response.json({ counts, serp: lastSerpInfo }, { headers: cors });
    }
    // Weekly refresh (pg_cron, Saturday) of common job searches so the Jobs tab is always full. Protected by NOTIFY_SECRET.
    if (body.kind === "jobs_warm") {
      const secret = Deno.env.get("NOTIFY_SECRET") ?? "";
      if (!secret || req.headers.get("x-notify-secret") !== secret) {
        return Response.json({ error: "forbidden" }, { status: 403, headers: cors });
      }
      const qs: string[] = Array.isArray(body.queries) && body.queries.length
        ? body.queries.map((x: unknown) => normalise(String(x))).filter(Boolean).slice(0, 14)
        : ["jobs", "وظائف", "محاسب", "مبيعات", "خدمة عملاء", "مهندس", "مهندس زراعي", "مدرس", "طبيب",
           "فني كهرباء", "مهندس ميكانيكا", "مهندس بترول"];
      const counts: Record<string, number> = {};
      for (const one of qs) {
        const found = await fetchJobs(one);
        if (found.length) {
          await supabase.from("external_jobs").upsert(
            found.map((j) => ({ ...j, updated_at: new Date().toISOString() })), { onConflict: "url" });
          await supabase.from("external_search_cache").upsert({ query: `jobs:${one}`, fetched_at: new Date().toISOString(), results: found.length });
        }
        counts[one] = found.length;
      }
      return Response.json({ counts, serp: lastSerpInfo }, { headers: cors });
    }
    if (body.kind === "deals_image_repair") {
      const { data } = await supabase.from("external_search_cache")
        .select("fetched_at").eq("query", "repair:deal_images").maybeSingle();
      if (data && Date.now() - new Date(data.fetched_at).getTime() < 90_000) {
        return Response.json({ repaired: 0, cleared: 0, checked: 0, throttled: true }, { headers: cors });
      }
      await supabase.from("external_search_cache").upsert(
        { query: "repair:deal_images", fetched_at: new Date().toISOString(), results: 0 });
      const r = await repairBrokenDealImages(24);
      return Response.json(r, { headers: cors });
    }
    if (body.kind === "deals") {
      const dq = normalise(String(body.q ?? "")) || "عروض";
      let live = body.live === true;
      let userLimit = false;
      if (live && (await canUseOutsideApi(`deals:${dq}`, 72)) === "ok" && !(await userMaySearch(req, body))) {
        live = false;
        userLimit = true;
      }
      const out = await searchDeals(dq, live, false, visitorCountry(req,body));
      const res = userLimit ? { ...out, limited: true, limit_reason: "user", user_limit: lastLimit, guest: lastLimit === GUEST_DAILY_LIMIT && lastLimit !== USER_DAILY_LIMIT } : out;
      return Response.json(res, { headers: cors });
    }
    // "بأقل من 100/200/500/1000": saved store items under a price, from every section. No outside search.
    if (body.kind === "under") {
      const max = Math.min(Math.max(Number(body.max) || 100, 10), 100000);
      const page = Math.max(0, Math.min(Number(body.page) || 0, 20));
      const { data, error } = await supabase.from("external_products").select("*")
        .gt("price", 0).lte("price", max)
        .order("updated_at", { ascending: false })
        .range(page * 40, page * 40 + 39);
      if (error) throw error;
      const seen = new Set<string>();
      const products = (data ?? []).filter((p) => {
        const k = String(p.title ?? "").trim().toLowerCase().slice(0, 60);
        // Very low prices are usually another currency; foreign pages too.
        if (!k || seen.has(k) || JUNK_TITLE.test(k) || ABROAD.test(k) || ABROAD_URL.test(p.product_url ?? "") ||
            Number(p.price) < 10 || EXPENSIVE.test(k)) return false;
        seen.add(k);
        return true;
      });
      return Response.json({ products }, { headers: cors });
    }

    // Admins only: how many outside searches are left with each provider.
    if (body.kind === "balance") {
      const uid = await accountId(req);
      const { data: admin } = uid
        ? await supabase.from("admins").select("user_id").eq("user_id", uid).maybeSingle()
        : { data: null };
      if (!admin) return Response.json({ error: "admins only" }, { status: 403, headers: cors });
      const get = async (url: string, headers: Record<string, string> = {}) => {
        try {
          const r = await fetch(url, { headers, signal: AbortSignal.timeout(10000) });
          return r.ok ? await r.json() : { error: `HTTP ${r.status}` };
        } catch (e) {
          return { error: String(e).slice(0, 120) };
        }
      };
      const [serper, serpapi] = await Promise.all([
        SERPER_KEY ? get("https://google.serper.dev/account", { "X-API-KEY": SERPER_KEY }) : null,
        SERPAPI_KEY ? get(`https://serpapi.com/account.json?api_key=${SERPAPI_KEY}`) : null,
      ]);
      const since = new Date(Date.now() - 24 * 3600_000).toISOString();
      const { count } = await supabase.from("external_search_cache")
        .select("query", { count: "exact", head: true }).gte("fetched_at", since);
      return Response.json({
        serper: serper && { credits_left: serper.balance ?? null, error: serper.error ?? null },
        serpapi: serpapi && {
          searches_left: serpapi.total_searches_left ?? serpapi.plan_searches_left ?? null,
          used_this_month: serpapi.this_month_usage ?? null,
          plan: serpapi.plan_name ?? null,
          error: serpapi.error ?? null,
        },
        today: { used: count ?? 0, limit: DAILY_LIMIT },
      }, { headers: cors });
    }
    if (body.kind === "lessons") {
      const lq = normalise(String(body.q ?? "")) || "شرح دروس";
      let live = body.live === true;
      let userLimit = false;
      if (live && (await canUseOutsideApi(`lessons:v2:${lq}`, 168)) === "ok" && !(await userMaySearch(req, body))) {
        live = false;
        userLimit = true;
      }
      const out = await searchLessons(lq, live);
      const res = userLimit ? { ...out, limited: true, limit_reason: "user", user_limit: lastLimit } : out;
      return Response.json(res, { headers: cors });
    }
    if (body.kind === "jobs") {
      const out = await searchJobs(normalise(String(body.q ?? "")) || "jobs", body.live === true,
        () => userMaySearch(req, body));
      return Response.json(out, { headers: cors });
    }
    // Category pages search the category's name: results stay valid for a month.
    const browse = body.kind === "category";
    // Outside Egypt: shops in the visitor's own country.
    const cc = visitorCountry(req, body);
    if (cc !== "EG") {
      return Response.json(await searchAbroad(req, body, cc, q, categoryId, browse), { headers: cors });
    }
    const cacheHours = browse ? 720 : CACHE_HOURS;
    if (q.length < 2) return Response.json({ products: [], live: false }, { headers: cors });

    // live=false → only return saved results (costs nothing). The app asks for a live
    // search only when the user taps "search online stores".
    const wantLive = body.live === true;
    let live = false;
    const ctx = await searchContext(q, categoryId);
    // Car category pages search the car sites with a proper phrase, not the category's English name.
    if (categoryId && !ctx.names.length) return Response.json({ products: [], live: false }, { headers: cors });
    const sq = !browse ? q : ctx.cars ? carBrowseQuery(ctx.names) : ctx.special?.q ?? q;
    const key = cacheKey(sq, categoryId, browse);
    const outsideQuery = !browse && categoryId ? `${sq} ${ctx.cars ? carBrowseQuery(ctx.names) : ctx.special?.q ?? ctx.names[0]}` : sq;
    // Sections with nothing to buy online (homemade food, jobs...) never spend a search.
    const noStores = !ctx.cars && ctx.special?.sites?.length === 0;
    let allowed = wantLive && !noStores ? await canUseOutsideApi(key, cacheHours) : "cached";
    let userLimit = false;
    if (allowed === "ok" && !(await userMaySearch(req, body))) {
      allowed = "limit";
      userLimit = true;
    }
    if (allowed === "ok") {
      const rawFound = await fromSerpApi(outsideQuery, categoryId, ctx);
      const found = !categoryId && boatQuery(q) ? rawFound.filter(p => relevantWebTitle(q, p.title)) : rawFound;
      // Broad search only: avoid leaking results across explicitly selected categories.
      const relatedLinks = !categoryId && !browse && !found.length ? await webSearchLinks(sq) : [];
      if (relatedLinks.length) {
        const { error } = await supabase.from("external_products").upsert(relatedLinks.map(p => ({ ...p, provider: `web-link:${key}`, updated_at: new Date().toISOString() })), { onConflict: "provider,product_url" });
        if (error) console.error("web links cache", error.message);
      }
      if (found.length) {
        const { error } = await supabase.from("external_products")
          .upsert(uniqueLinks(found).map((p) => ({ ...p, provider: `serpapi:${key}`, query: q, updated_at: new Date().toISOString() })),
            { onConflict: "provider,product_url" });
        if (error) throw error;
      }
      await supabase.from("external_search_cache")
        .upsert({ query: key, fetched_at: new Date().toISOString(), results: uniqueLinks([...found, ...relatedLinks]).length });
      live = true;
    }

    const cachedProducts = noToys(await fromDatabase(q, categoryId, browse), ctx);
    const products = !categoryId && boatQuery(q) ? cachedProducts.filter(p => relevantWebTitle(q, p.title)) : cachedProducts;
    const { data: webLinks } = !categoryId && !browse
      ? await supabase.from("external_products").select(SELECT).eq("provider", `web-link:${key}`).order("updated_at", { ascending: false }).limit(10)
      : { data: [] };
    const links = (webLinks ?? []).filter(p => safeExternalUrl(p.product_url) && !!siteName(p.product_url) && relevantWebTitle(q, p.title));
    // Direct store search is free, and is explicitly labelled as a shortcut, not a found product.
    if (!categoryId && !browse && !products.length) {
      const slug = encodeURIComponent(q.replace(/\s+/g, "-"));
      const path = boatQuery(q) ? "vehicles/boats-watercraft" : "ads";
      links.push({ id: 0, provider: "direct-search", source: "Dubizzle (OLX)", title: q,
        product_url: `https://www.dubizzle.com.eg/${path}/q-${slug}/`, price: null, currency: "EGP", image_url: null,
        rating: null, reviews_count: null, category_id: null,
        previous_price: null, price_dropped_at: null, low_30: null, high_30: null, tracked_since: null });
    }
    const out = {
      products, links, live, limited: allowed === "limit",
      ...(allowed === "limit" ? { limit_reason: userLimit ? "user" : "daily", user_limit: lastLimit, guest: lastLimit === GUEST_DAILY_LIMIT && lastLimit !== USER_DAILY_LIMIT } : {}),
    };
    return Response.json(out, { headers: cors });
  } catch (e) {
    console.error(e);
    return Response.json({ products: [], error: "search unavailable" }, { status: 500, headers: cors });
  }
}
