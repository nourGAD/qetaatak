// Building materials prices in Egypt (steel, cement, bricks): Gemini with Google Search reads today's
// published prices; values outside sane ranges are dropped and the admin can correct any price in the app.
import { fetchRetry } from "../_shared/http.ts";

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

export async function refreshMaterials(supabase: Db) {
  const key = Deno.env.get("GEMINI_API_KEY");
  if (!key) return { materials: "no gemini key" };
  const list = MATERIALS.map((m) => `- ${m.key}: ${m.ar} (EGP per ${m.unit === "ton" ? "ton" : "1000 bricks"})`).join("\n");
  const prompt = `Use Google Search to find TODAY's published prices in Egypt for these building materials.
Prices are in Egyptian pounds. Steel and cement are per ton delivered to the market (factory/dealer price), bricks per 1000.
${list}
Answer with ONLY a JSON object, no other text:
{"date":"YYYY-MM-DD of the prices","items":[{"key":"steel_ezz","price":12345,"source":"website name"}]}
Use null for "price" when you can't find a recent price (from the last 7 days). Never guess.`;
  const model = Deno.env.get("GEMINI_MODEL") ?? "gemini-2.5-flash";
  const res = await fetchRetry(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${key}`, {
    signal: AbortSignal.timeout(60000),
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ contents: [{ parts: [{ text: prompt }] }], tools: [{ google_search: {} }], generationConfig: { temperature: 0 } }),
  });
  if (!res.ok) return { materials: `gemini ${res.status}` };
  const out = await res.json();
  const text: string = out?.candidates?.[0]?.content?.parts?.map((p: { text?: string }) => p.text ?? "").join("") ?? "";
  const m = text.match(/\{[\s\S]*\}/);
  if (!m) return { materials: "no json" };
  let data: { date?: string; items?: { key?: string; price?: number | null; source?: string }[] };
  try {
    data = JSON.parse(m[0]);
  } catch {
    return { materials: "bad json" };
  }
  const now = new Date().toISOString();
  const { data: old } = await supabase.from("material_prices").select("key, price, manual_until");
  const prev = new Map<string, { price: number | null; manual_until: string | null }>(
    (old ?? []).map((r: Record<string, unknown>) => [String(r.key), { price: r.price as number | null, manual_until: r.manual_until as string | null }]),
  );
  let saved = 0;
  for (const it of data.items ?? []) {
    const def = MATERIALS.find((x) => x.key === it.key);
    const price = Number(it.price);
    if (!def || !Number.isFinite(price) || price < def.min || price > def.max) continue;
    const p = prev.get(def.key);
    // A price the admin typed in wins for 2 days.
    if (p?.manual_until && new Date(p.manual_until).getTime() > Date.now()) continue;
    const row = {
      key: def.key, name_ar: def.ar, name_en: def.en, unit: def.unit, country: "EG",
      price: Math.round(price),
      prev_price: p?.price != null && Math.round(price) !== Number(p.price) ? p.price : undefined,
      source: String(it.source ?? "").slice(0, 60) || null,
      price_date: /^\d{4}-\d{2}-\d{2}$/.test(String(data.date ?? "")) ? data.date : null,
      updated_at: now,
    };
    const { error } = await supabase.from("material_prices").upsert(row, { onConflict: "key" });
    if (!error) saved++;
  }
  return { materials: saved };
}
