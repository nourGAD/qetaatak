// WhatsApp Cloud API webhook: confirms users' phone numbers for free.
// The user taps "أكّد رقمك" in the app → WhatsApp opens with "تأكيد 123456" to Qetaatak's number →
// Meta sends the message here (with the sender's number) → we mark the number verified and reply.
//
// Secrets (Supabase → Edge Functions → Secrets):
//   WA_VERIFY_TOKEN  any text; the same text goes in Meta's webhook settings ("Verify token")
//   WA_APP_SECRET    Meta app secret, to check messages really come from Meta
//   WA_TOKEN         (optional) access token, to reply "✅ اتأكد رقمك"
//   WA_PHONE_ID      (optional) the WhatsApp phone number ID, for the reply
import { createClient } from "npm:@supabase/supabase-js@2";
import { channelCoupons, channelCouponBlocks, splitChannelBlocks } from "../_shared/channel_deals.ts";
import { fetchRetry } from "../_shared/http.ts";

const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const VERIFY_TOKEN = Deno.env.get("WA_VERIFY_TOKEN") ?? "";
const APP_SECRET = Deno.env.get("WA_APP_SECRET") ?? "";
const WA_TOKEN = Deno.env.get("WA_TOKEN") ?? "";
const WA_PHONE_ID = Deno.env.get("WA_PHONE_ID") ?? "";

async function validSignature(body: string, header: string | null): Promise<boolean> {
  if (!APP_SECRET) return false; // never accept unsigned messages
  if (!header?.startsWith("sha256=")) return false;
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(APP_SECRET), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(body)));
  const hex = [...sig].map((b) => b.toString(16).padStart(2, "0")).join("");
  const given = header.slice(7);
  if (given.length !== hex.length) return false;
  let diff = 0;
  for (let i = 0; i < hex.length; i++) diff |= hex.charCodeAt(i) ^ given.charCodeAt(i);
  return diff === 0;
}

async function reply(to: string, text: string): Promise<boolean> {
  if (!WA_TOKEN || !WA_PHONE_ID) return false;
  // A reply within 24 hours of the user's message is free.
  const response = await fetchRetry(`https://graph.facebook.com/v21.0/${WA_PHONE_ID}/messages`, {
    method: "POST",
    headers: { Authorization: `Bearer ${WA_TOKEN}`, "Content-Type": "application/json" },
    body: JSON.stringify({ messaging_product: "whatsapp", to, type: "text", text: { body: text } }),
  }).catch(() => null);
  return response?.ok === true;
}

// Reply only to a customer's explicit request; never send unsolicited marketing DMs.
async function replyDeals(to: string, lang: "ar" | "en") {
  if (!WA_TOKEN || !WA_PHONE_ID) return;
  const coupons = channelCouponBlocks(await channelCoupons(supabase), lang);
  const messages = splitChannelBlocks([
    lang === "ar" ? "🏷️ أكواد خصم:" : "🏷️ Coupons:",
    ...coupons,
    "https://qetaatak.com",
  ]);
  for (const message of messages) {
    if (!await reply(to, message)) break;
  }
}

Deno.serve(async (req) => {
  const url = new URL(req.url);
  // Meta checks the webhook once when it is set up.
  if (req.method === "GET") {
    if (VERIFY_TOKEN && url.searchParams.get("hub.mode") === "subscribe" &&
        url.searchParams.get("hub.verify_token") === VERIFY_TOKEN) {
      return new Response(url.searchParams.get("hub.challenge") ?? "", { status: 200 });
    }
    return new Response("forbidden", { status: 403 });
  }
  if (req.method !== "POST") return new Response("method", { status: 405 });

  const raw = await req.text();
  if (!(await validSignature(raw, req.headers.get("x-hub-signature-256")))) {
    return new Response("bad signature", { status: 401 });
  }
  // deno-lint-ignore no-explicit-any
  let body: any;
  try {
    body = JSON.parse(raw);
  } catch {
    return new Response("ok");
  }
  for (const entry of body?.entry ?? []) {
    for (const change of entry?.changes ?? []) {
      for (const msg of change?.value?.messages ?? []) {
        const from = String(msg?.from ?? "");
        const text = String(msg?.text?.body ?? "");
        if (!from) continue;
        const command = text.trim().toLowerCase();
        const arabic = ["عروض", "خصومات", "كوبونات", "اكواد الخصم", "أكواد الخصم"];
        const english = ["deals", "coupons", "discounts"];
        if (arabic.includes(command) || english.includes(command)) {
          // Finish the HTTP acknowledgement promptly while the user-requested replies are sent.
          const work = replyDeals(from, english.includes(command) ? "en" : "ar")
            .catch(() => console.error("WhatsApp deals reply failed"));
          const runtime = (globalThis as typeof globalThis & {
            EdgeRuntime?: { waitUntil(promise: Promise<unknown>): void };
          }).EdgeRuntime;
          if (runtime) runtime.waitUntil(work);
          else await work;
          continue;
        }
        if (!/\d{6}/.test(text)) continue;
        const { data: ok } = await supabase.rpc("confirm_phone_from_whatsapp", { p_from: from, p_text: text });
        await reply(from, ok
          ? "✅ تمام، رقمك اتأكد على قطعتك. هتظهر علامة «رقم متأكد» على إعلاناتك."
          : "الكود ده مش صح أو خلص وقته، أو الرقم ده مش نفس رقمك في التطبيق. اطلب كود جديد من التطبيق.");
      }
    }
  }
  // Meta needs a quick 200 or it retries.
  return new Response("ok");
});
