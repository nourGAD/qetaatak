// قطعتك — AI listing helper.
// The app sends one photo; Gemini suggests a title, category, condition, description and a price range.
// Needs the function secret GEMINI_API_KEY (free key from https://aistudio.google.com/apikey).
// Optional: GEMINI_MODEL (default gemini-2.5-flash), AI_DAILY_LIMIT (default 15 per user per day).
import { geminiModels } from "../_shared/gemini.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { withCors } from "../_shared/cors.ts";
import { fetchRetry } from "../_shared/http.ts";
import { failDetail, reportStatus } from "../_shared/status.ts";

const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve(withCors(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const key = Deno.env.get("GEMINI_API_KEY");
    if (!key) return Response.json({ error: "not_configured" }, { status: 503, headers: cors });

    // Logged-in users only.
    const jwt = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: auth } = await supabase.auth.getUser(jwt);
    const user = auth?.user;
    if (!user) return Response.json({ error: "login" }, { status: 401, headers: cors });

    const limit = Number(Deno.env.get("AI_DAILY_LIMIT") ?? "15");
    const { data: ok } = await supabase.rpc("ai_take", { p_user: user.id, p_limit: limit });
    if (ok === false) return Response.json({ error: "limit" }, { status: 429, headers: cors });

    const body = await req.json();
    const image = String(body.image ?? ""); // base64 JPEG (already resized on the phone)
    if (!image || image.length > 2_500_000) return Response.json({ error: "bad_image" }, { status: 400, headers: cors });
    // The real type from the first bytes: iPhones can send HEIC, some phones WebP / PNG.
    const head = atob(image.slice(0, 24));
    const mime = head.startsWith("\xFF\xD8") ? "image/jpeg"
      : head.startsWith("\x89PNG") ? "image/png"
      : head.startsWith("RIFF") && head.slice(8, 12) === "WEBP" ? "image/webp"
      : /ftyp(heic|heix|hevc|mif1|msf1)/.test(head) ? "image/heic"
      : /ftypheif/.test(head) ? "image/heif"
      : "";
    if (!mime) return Response.json({ error: "bad_image" }, { status: 400, headers: cors });
    const lang = body.lang === "en" ? "en" : "ar";

    // Leaf categories the model can choose from.
    const { data: cats } = await supabase.from("categories").select("id, parent_id, name_en, name_ar");
    const parents = new Set((cats ?? []).map((c) => c.parent_id).filter((x) => x != null));
    const byId = new Map((cats ?? []).map((c) => [c.id, c]));
    const leaves = (cats ?? []).filter((c) => !parents.has(c.id)).map((c) => {
      const p = c.parent_id ? byId.get(c.parent_id) : null;
      return `${c.id}: ${p ? p.name_en + " > " : ""}${c.name_en}`;
    });

    const prompt = `You help people in Egypt post items for sale on a marketplace app.
Look at the photo and return ONLY JSON with these keys:
- "title": short listing title in ${lang === "ar" ? "Egyptian Arabic (brand/model names may stay in English)" : "English"}, max 60 chars, include brand/model/size if visible.
- "description": 2-4 short lines in ${lang === "ar" ? "Egyptian Arabic" : "English"} describing what is visible (color, condition, notable details). Do not invent facts you can't see.
- "category_id": the best number from this list:
${leaves.join("\n")}
- "condition": "new" or "used".
- "price_low" and "price_high": a realistic price range in Egyptian pounds (EGP) for this item in its condition in Egypt today, as integers. Use null if you can't tell.
If the photo shows no sellable item, return {"error":"no_item"}.`;

    // Try the main model, then lighter ones when one is out of quota / unavailable.
    let res: Response | null = null;
    let failure = "";
    for (const model of await geminiModels(key)) {
      try {
        res = await fetchRetry(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${key}`, {
        signal: AbortSignal.timeout(22000),
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({
          contents: [{ parts: [{ text: prompt }, { inline_data: { mime_type: mime, data: image } }] }],
          generationConfig: {
            responseMimeType: "application/json",
            temperature: 0.3,
            // A quick look is enough here; long "thinking" made answers take over a minute.
            ...(/gemini-3/.test(model) ? { thinkingConfig: { thinkingLevel: "low" } }
              : /gemini-2\.5/.test(model) ? { thinkingConfig: { thinkingBudget: 0 } } : {}),
          },
        }),
        });
      } catch (e) {
        failure = `${model}: ${String(e).slice(0, 160)}`;
        console.error("gemini", failure);
        res = null;
        continue; // timeout / network: try the next model
      }
      if (res.ok) break;
      const body = await res.text();
      failure = `${model}: ${failDetail(res.status, body)}`;
      console.error("gemini", model, res.status, body.slice(0, 300));
      if (![429, 404, 500, 503].includes(res.status)) break; // a bad request won't get better with another model
      res = null;
    }
    if (!res || !res.ok) {
      await reportStatus("gemini", false, failure);
      return Response.json({ error: "ai_failed", detail: failure }, { status: 502, headers: cors });
    }
    await reportStatus("gemini", true);
    const out = await res.json();
    const text = out?.candidates?.[0]?.content?.parts?.map((p: { text?: string }) => p.text ?? "").join("") ?? "";
    let data: Record<string, unknown>;
    try {
      data = JSON.parse(text.replace(/^```(json)?|```$/g, "").trim());
    } catch {
      return Response.json({ error: "ai_failed" }, { status: 502, headers: cors });
    }
    if (data.error) return Response.json({ error: String(data.error) }, { headers: cors });
    const catId = Number(data.category_id);
    return Response.json({
      title: String(data.title ?? "").slice(0, 120),
      description: String(data.description ?? "").slice(0, 1500),
      category_id: byId.has(catId) && !parents.has(catId) ? catId : null,
      condition: data.condition === "new" ? "new" : "used",
      price_low: Number.isFinite(Number(data.price_low)) ? Math.round(Number(data.price_low)) : null,
      price_high: Number.isFinite(Number(data.price_high)) ? Math.round(Number(data.price_high)) : null,
    }, { headers: cors });
  } catch (e) {
    console.error(e);
    await reportStatus("ai_listing", false, String(e).slice(0, 200));
    return Response.json({ error: "server", detail: String(e).slice(0, 200) }, { status: 500, headers: cors });
  }
}));
