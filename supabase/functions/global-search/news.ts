// "قطعتك الإخبارية": headlines from Google News RSS (title + source + link only, the reader opens the
// publisher's page) and gold prices worked out from the world gold price and exchange rates.
// Runs from pg_cron every 30 minutes; nothing here costs money.

// deno-lint-ignore no-explicit-any
type Db = any;

const COUNTRIES = ["EG", "SA", "AE"] as const;
const TOPICS: Record<string, string> = {
  top: "",
  business: "/headlines/section/topic/BUSINESS",
  sports: "/headlines/section/topic/SPORTS",
};

/** Arabic publishers' own feeds (shown to every country, stored as country "ALL"). */
const PUBLISHER_FEEDS: { topic: string; source: string; url: string; country?: string }[] = [
  { country: "EG", topic: "top", source: "اليوم السابع", url: "https://www.youm7.com/rss/SectionRss?SectionID=65" },
  { country: "EG", topic: "business", source: "اليوم السابع", url: "https://www.youm7.com/rss/SectionRss?SectionID=297" },
  { country: "EG", topic: "sports", source: "اليوم السابع", url: "https://www.youm7.com/rss/SectionRss?SectionID=298" },
  { topic: "top", source: "BBC عربي", url: "https://feeds.bbci.co.uk/arabic/rss.xml" },
  { topic: "top", source: "CNN بالعربية", url: "https://arabic.cnn.com/api/v1/rss/rss.xml" },
  { topic: "top", source: "RT عربي", url: "https://arabic.rt.com/rss/" },
  { topic: "business", source: "CNN بالعربية", url: "https://arabic.cnn.com/api/v1/rss/business/rss.xml" },
  { topic: "business", source: "RT عربي", url: "https://arabic.rt.com/rss/business/" },
  { topic: "sports", source: "CNN بالعربية", url: "https://arabic.cnn.com/api/v1/rss/sport/rss.xml" },
  { topic: "sports", source: "RT عربي", url: "https://arabic.rt.com/rss/sport/" },
  { topic: "sports", source: "BBC عربي", url: "https://feeds.bbci.co.uk/arabic/sports/rss.xml" },
];

function decode(s: string): string {
  return s
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1")
    .replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'")
    .replace(/&#(\d+);/g, (_, n) => String.fromCharCode(Number(n)))
    .replace(/<[^>]+>/g, "")
    .trim();
}

function tag(block: string, name: string): string {
  const m = block.match(new RegExp(`<${name}(?:\\s[^>]*)?>([\\s\\S]*?)</${name}>`, "i"));
  return m ? decode(m[1]) : "";
}

export function parseRss(xml: string, limit = 30, fixedSource = "") {
  const out: { title: string; source: string; url: string; published_at: string | null }[] = [];
  for (const m of xml.matchAll(/<item[\s>]([\s\S]*?)<\/item>/g)) {
    const b = m[1];
    const source = fixedSource || tag(b, "source") || tag(b, "News:Source");
    let title = tag(b, "title");
    if (source && title.endsWith(` - ${source}`)) title = title.slice(0, -(source.length + 3)).trim();
    const url = tag(b, "link");
    if (!title || !/^https:\/\//.test(url)) continue;
    const d = new Date(tag(b, "pubDate"));
    out.push({ title: title.slice(0, 300), source: source.slice(0, 80), url, published_at: isNaN(d.getTime()) ? null : d.toISOString() });
    if (out.length >= limit) break;
  }
  return out;
}

async function getFeed(url: string) {
  const r = await fetch(url, {
    signal: AbortSignal.timeout(12000),
    headers: { "user-agent": "Mozilla/5.0 (compatible; QetaatakNews/1.0)", accept: "application/rss+xml, application/xml, text/xml" },
  });
  if (!r.ok) throw new Error(`HTTP ${r.status}`);
  return await r.text();
}

async function save(supabase: Db, rows: Record<string, unknown>[]) {
  if (!rows.length) return 0;
  const { error } = await supabase.from("news_items").upsert(rows, { onConflict: "country,topic,url", ignoreDuplicates: true });
  if (error) throw error;
  return rows.length;
}

export async function refreshNews(supabase: Db) {
  const counts: Record<string, number | string> = {};
  // 1) Per country: Google News (refuses some server addresses; publishers' feeds below cover that).
  for (const cc of COUNTRIES) {
    for (const [topic, path] of Object.entries(TOPICS)) {
      const key = `${cc}_${topic}`;
      const tries = [`https://news.google.com/rss${path}?hl=ar&gl=${cc}&ceid=${cc}:ar`];
      for (const url of tries) {
        try {
          const rows = parseRss(await getFeed(url)).map((x) => ({ ...x, country: cc, topic }));
          counts[key] = await save(supabase, rows);
          if (rows.length) break;
        } catch (e) {
          counts[key] = String(e).slice(0, 40);
        }
      }
    }
  }
  // 2) Publishers' own feeds, for everyone.
  for (const f of PUBLISHER_FEEDS) {
    const cc = f.country ?? "ALL";
    const key = `${cc}_${f.topic}_${f.source}`;
    try {
      counts[key] = await save(supabase, parseRss(await getFeed(f.url), 20, f.source).map((x) => ({ ...x, country: cc, topic: f.topic })));
    } catch (e) {
      counts[key] = String(e).slice(0, 40);
    }
  }
  await supabase.from("news_items").delete().lt("created_at", new Date(Date.now() - 3 * 864e5).toISOString());
  return counts;
}

const GRAM_PER_OUNCE = 31.1034768;
const CURRENCIES = ["EGP", "SAR", "AED", "KWD", "QAR", "USD"];

export async function refreshGold(supabase: Db) {
  const g = await fetch("https://api.gold-api.com/price/XAU", { signal: AbortSignal.timeout(10000) });
  const ounce = Number((await g.json())?.price);
  if (!g.ok || !(ounce > 100)) return { gold: `gold ${g.status}` };
  const f = await fetch("https://open.er-api.com/v6/latest/USD", { signal: AbortSignal.timeout(10000) });
  const rates = (await f.json())?.rates ?? {};
  if (!f.ok || !rates.EGP) return { gold: `fx ${f.status}` };

  const now = new Date();
  await supabase.from("gold_history").insert({ ounce_usd: ounce, rates: Object.fromEntries(CURRENCIES.map((c) => [c, rates[c]])) });
  // Price about 24 hours ago, for the daily change.
  const { data: old } = await supabase.from("gold_history").select("ounce_usd, rates")
    .lte("taken_at", new Date(now.getTime() - 23 * 36e5).toISOString())
    .order("taken_at", { ascending: false }).limit(1).maybeSingle();

  const rows = CURRENCIES.filter((c) => Number(rates[c]) > 0).map((c) => {
    const gram24 = (ounce / GRAM_PER_OUNCE) * Number(rates[c]);
    const before = old ? (Number(old.ounce_usd) / GRAM_PER_OUNCE) * Number(old.rates?.[c] ?? 0) : 0;
    return {
      currency: c,
      ounce: Math.round(ounce * Number(rates[c]) * 100) / 100,
      k24: Math.round(gram24 * 100) / 100,
      k21: Math.round(gram24 * 0.875 * 100) / 100,
      k18: Math.round(gram24 * 0.75 * 100) / 100,
      change_pct: before > 0 ? Math.round(((gram24 - before) / before) * 10000) / 100 : null,
      updated_at: now.toISOString(),
    };
  });
  const { error } = await supabase.from("gold_prices").upsert(rows, { onConflict: "currency" });
  if (error) throw error;
  await supabase.from("gold_history").delete().lt("taken_at", new Date(now.getTime() - 8 * 864e5).toISOString());
  return { gold: "ok", ounce_usd: ounce, egp_k21: rows.find((r) => r.currency === "EGP")?.k21 };
}
