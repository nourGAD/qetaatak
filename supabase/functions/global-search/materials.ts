// Building materials prices in Egypt (steel, cement, bricks): Gemini with Google Search reads today's
// published prices; values outside sane ranges are dropped and the admin can correct any price in the app.
import { geminiModel } from "../_shared/gemini.ts";
import { fetchRetry } from "../_shared/http.ts";
import { failDetail, reportStatus } from "../_shared/status.ts";

// deno-lint-ignore no-explicit-any
type Db = any;

export const MATERIALS: { key: string; ar: string; en: string; unit: string; min: number; max: number }[] = [
  { key: "steel_ezz", ar: "حديد عز", en: "Ezz steel", unit: "ton", min: 15000, max: 90000 },
  { key: "steel_beshay", ar: "حديد بشاي", en: "Beshay steel", unit: "ton", min: 15000, max: 90000 },
  { key: "steel_egyptian", ar: "حديد المصريين", en: "Al Masryeen steel", unit: "ton", min: 15000, max: 90000 },
  { key: "steel_garhy", ar: "حديد الجارحي", en: "Al Garhy steel", unit: "ton", min: 15000, max: 90000 },
  { key: "steel_suez", ar: "حديد السويس للصلب", en: "Suez Steel", unit: "ton", min: 15000, max: 90000 },
  { key: "steel_marakby", ar: "حديد المراكبي", en: "Al Marakby steel", unit: "ton", min: 15000, max: 90000 },
  { key: "cement_suez", ar: "أسمنت السويس", en: "Suez cement", unit: "ton", min: 1000, max: 10000 },
  { key: "cement_helwan", ar: "أسمنت حلوان", en: "Helwan cement", unit: "ton", min: 1000, max: 10000 },
  { key: "cement_arish", ar: "أسمنت العريش (العسكري)", en: "Arish cement (army)", unit: "ton", min: 1000, max: 10000 },
  { key: "cement_masryeen", ar: "أسمنت المصريين", en: "Al Masryeen cement", unit: "ton", min: 1000, max: 10000 },
  { key: "cement_sinai", ar: "أسمنت سيناء", en: "Sinai cement", unit: "ton", min: 1000, max: 10000 },
  { key: "bricks_red", ar: "طوب أحمر", en: "Red bricks", unit: "thousand", min: 500, max: 10000 },
];

/** Today's snippets from news and price sites (Serper), so Gemini reads real published numbers. */
async function priceSnippets(serperKey: string): Promise<string[]> {
  const queries = ["أسعار الحديد اليوم في مصر", "سعر طن حديد عز اليوم", "أسعار الأسمنت اليوم في مصر", "سعر الطوب الأحمر اليوم"];
  const out: string[] = [];
  for (const q of queries) {
    for (const kind of ["news", "search"]) {
      try {
        const r = await fetchRetry(`https://google.serper.dev/${kind}`, {
          method: "POST",
          signal: AbortSignal.timeout(12000),
          headers: { "X-API-KEY": serperKey, "content-type": "application/json" },
          body: JSON.stringify({ q, gl: "eg", hl: "ar", num: 10, ...(kind === "news" ? { tbs: "qdr:w" } : {}) }),
        });
        if (!r.ok) {
          await reportStatus("serper", false, failDetail(r.status, await r.text()));
          continue;
        }
        const j = await r.json();
        for (const it of [...(j.news ?? []), ...(j.organic ?? [])]) {
          const t = `${it.date ?? ""} | ${it.source ?? it.link ?? ""} | ${it.title ?? ""} — ${it.snippet ?? ""}`;
          if (/\d/.test(t)) out.push(t.slice(0, 400));
        }
      } catch { /* next */ }
    }
  }
  return [...new Set(out)].slice(0, 60);
}

async function askGemini(key: string, prompt: string, grounded: boolean): Promise<{ status: string; text: string }> {
  try {
    return await askGeminiOnce(key, prompt, grounded);
  } catch (e) {
    return { status: String(e).slice(0, 80), text: "" };
  }
}

async function askGeminiOnce(key: string, prompt: string, grounded: boolean): Promise<{ status: string; text: string }> {
  const model = await geminiModel(key);
  const res = await fetchRetry(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${key}`, {
    signal: AbortSignal.timeout(40000),
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      contents: [{ parts: [{ text: prompt }] }],
      ...(grounded ? { tools: [{ google_search: {} }] } : {}),
      generationConfig: grounded ? { temperature: 0 } : { temperature: 0, responseMimeType: "application/json" },
    }),
  });
  if (!res.ok) {
    const body = await res.text();
    await reportStatus("gemini", false, failDetail(res.status, body));
    return { status: `gemini ${res.status}: ${body.slice(0, 160)}`, text: "" };
  }
  await reportStatus("gemini", true);
  const out = await res.json();
  return { status: "ok", text: out?.candidates?.[0]?.content?.parts?.map((p: { text?: string }) => p.text ?? "").join("") ?? "" };
}

export async function refreshMaterials(supabase: Db) {
  const key = Deno.env.get("GEMINI_API_KEY");
  if (!key) return { materials: 0, why: "no gemini key" };
  const list = MATERIALS.map((m) => `- ${m.key}: ${m.ar} (EGP per ${m.unit === "ton" ? "ton" : "1000 bricks"})`).join("\n");
  const shape = `Answer with ONLY a JSON object:
{"date":"YYYY-MM-DD","items":[{"key":"steel_ezz","price":12345,"source":"site name"}]}
Use null for "price" when the text has no recent price for an item. Never invent numbers.`;
  const serperKey = Deno.env.get("SERPER_API_KEY") ?? "";
  const snippets = serperKey ? await priceSnippets(serperKey) : [];
  // First read the numbers straight from the news text (fast, no AI); the AI only fills a thin result.
  const quick = readFromSnippets(snippets);
  if (quick.items.length >= 4) {
    return { materials: await save(supabase, quick), snippets: snippets.length, via: "snippets" };
  }
  let ask = snippets.length
    ? await askGemini(key, `These are today's Egyptian news and price-site snippets about building materials prices:
${snippets.join("\n")}

From these snippets only, give the latest price in Egyptian pounds for each item (steel and cement per ton, bricks per 1000).
If a snippet gives a range, use the middle. Items:
${list}
${shape}`, false)
    : { status: "no snippets", text: "" };
  let data = parse(ask.text);
  // No AI answer (quota, model change…): read the prices straight from the snippets.
  if (!data?.items?.some((i) => Number(i.price) > 0) && snippets.length) {
    const fromText = readFromSnippets(snippets);
    if (fromText.items.length) {
      const saved = await save(supabase, fromText);
      if (saved) return { materials: saved, snippets: snippets.length, gemini: ask.status, via: "snippets" };
    }
  }
  if (!data?.items?.some((i) => Number(i.price) > 0)) {
    // Fallback: let Gemini search Google itself.
    ask = await askGemini(key, `Use Google Search to find this week's published prices in Egypt (EGP) for:
${list}
${shape}`, true);
    data = parse(ask.text) ?? data;
  }
  const saved = await save(supabase, data);
  return { materials: saved, snippets: snippets.length, gemini: ask.status };
}

function parse(text: string): { date?: string; items?: { key?: string; price?: number | null; source?: string }[] } | null {
  const m = text.match(/\{[\s\S]*\}/);
  if (!m) return null;
  try {
    return JSON.parse(m[0]);
  } catch {
    return null;
  }
}

async function save(supabase: Db, data: { date?: string; items?: { key?: string; price?: number | null; source?: string }[] } | null) {
  if (!data?.items) return 0;
  const now = new Date().toISOString();
  const { data: old } = await supabase.from("material_prices").select("key, price, manual_until");
  const prev = new Map<string, { price: number | null; manual_until: string | null }>(
    (old ?? []).map((r: Record<string, unknown>) => [String(r.key), { price: r.price as number | null, manual_until: r.manual_until as string | null }]),
  );
  let saved = 0;
  for (const it of data.items) {
    const def = MATERIALS.find((x) => x.key === it.key);
    const price = Number(it.price);
    if (!def || !Number.isFinite(price) || price < def.min || price > def.max) continue;
    const p = prev.get(def.key);
    // A price the admin typed in wins for 2 days.
    if (p?.manual_until && new Date(p.manual_until).getTime() > Date.now()) continue;
    const row: Record<string, unknown> = {
      key: def.key, name_ar: def.ar, name_en: def.en, unit: def.unit, country: "EG",
      price: Math.round(price),
      source: String(it.source ?? "").slice(0, 60) || null,
      price_date: /^\d{4}-\d{2}-\d{2}$/.test(String(data.date ?? "")) ? data.date : null,
      updated_at: now,
    };
    if (p?.price != null && Math.round(price) !== Number(p.price)) row.prev_price = p.price;
    const { error } = await supabase.from("material_prices").upsert(row, { onConflict: "key" });
    if (!error) saved++;
  }
  return saved;
}

/** Words that name each item in Arabic news text. */
const NAMES: Record<string, RegExp> = {
  steel_ezz: /حديد\s*(?:شركة\s*)?عز|عز\s*الدخيلة|عز\s*للصلب/,
  steel_beshay: /بشاي/,
  steel_egyptian: /حديد\s*المصريين|المصريين\s*للحديد/,
  steel_garhy: /الجارحي/,
  steel_suez: /السويس\s*للصلب|حديد\s*السويس/,
  steel_marakby: /المراكبي/,
  cement_suez: /أسمنت\s*السويس|اسمنت\s*السويس/,
  cement_helwan: /أسمنت\s*حلوان|اسمنت\s*حلوان/,
  cement_arish: /العريش|العسكري/,
  cement_masryeen: /أسمنت\s*المصريين|اسمنت\s*المصريين/,
  cement_sinai: /أسمنت\s*سيناء|اسمنت\s*سيناء/,
  bricks_red: /الطوب\s*الأحمر|طوب\s*أحمر|الطوب\s*الاحمر/,
};

function toNumber(raw: string): number {
  const ascii = raw.replace(/[٠-٩]/g, (d) => String("٠١٢٣٤٥٦٧٨٩".indexOf(d))).replace(/[,٬.](?=\d{3}\b)/g, "");
  return Number(ascii.replace(/[^\d]/g, ""));
}

/** The median of the numbers that follow each item's name within a short distance, inside its sane range. */
export function readFromSnippets(snippets: string[]) {
  const items: { key: string; price: number; source: string }[] = [];
  for (const def of MATERIALS) {
    const re = NAMES[def.key];
    if (!re) continue;
    const found: number[] = [];
    for (const sn of snippets) {
      const m = sn.match(re);
      if (!m || m.index === undefined) continue;
      const after = sn.slice(m.index, m.index + 120);
      for (const n of after.matchAll(/[\d٠-٩][\d٠-٩,٬.]{2,8}/g)) {
        const v = toNumber(n[0]);
        // A price is followed by "جنيه" / "ج" / "للطن" (so years like 2026 are skipped).
        const tail = after.slice((n.index ?? 0) + n[0].length, (n.index ?? 0) + n[0].length + 14);
        if (!/^\s*(?:ألف\s*)?(?:جنيه|جنية|ج\b|ج\.|للطن|للألف|EGP)/.test(tail)) continue;
        if (v >= def.min && v <= def.max) {
          found.push(v);
          break;
        }
      }
    }
    if (!found.length) continue;
    found.sort((a, b) => a - b);
    items.push({ key: def.key, price: found[Math.floor(found.length / 2)], source: "أخبار اليوم" });
  }
  return { date: new Date().toISOString().slice(0, 10), items };
}
