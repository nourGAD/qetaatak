// قطعتك / Qetaatak — email notifications (Supabase Edge Function, Deno)
//
// Called only by the database (triggers + daily cron), never by the app.
// Payloads:
//   { "type": "welcome",     "user_id": "<uuid>" }
//   { "type": "new_listing", "listing_id": 123 }
//   { "type": "inactive" }
//
// Secrets (Supabase → Edge Functions → Secrets):
//   BREVO_API_KEY, SENDER_EMAIL, SENDER_NAME (optional), NOTIFY_SECRET, INACTIVE_DAYS (optional, default 14),
//   ADMIN_EMAIL (optional — where featured-listing requests go; defaults to SENDER_EMAIL)
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided automatically.

import { createClient } from "npm:@supabase/supabase-js@2";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);
const BREVO_API_KEY = Deno.env.get("BREVO_API_KEY") ?? "";
const SENDER_EMAIL = Deno.env.get("SENDER_EMAIL") ?? "";
const SENDER_NAME = Deno.env.get("SENDER_NAME") ?? "قطعتك Qetaatak";
const NOTIFY_SECRET = Deno.env.get("NOTIFY_SECRET") ?? "";
const INACTIVE_DAYS = Number(Deno.env.get("INACTIVE_DAYS") ?? "14");
const ADMIN_EMAIL = Deno.env.get("ADMIN_EMAIL") ?? SENDER_EMAIL;

type Lang = "ar" | "en";
type Recipient = { email: string; name: string | null; locale: string | null };

// ---------------------------------------------------------------- email

async function sendEmail(to: Recipient, subject: string, html: string): Promise<boolean> {
  const res = await fetch("https://api.brevo.com/v3/smtp/email", {
    method: "POST",
    headers: { "api-key": BREVO_API_KEY, "content-type": "application/json", accept: "application/json" },
    body: JSON.stringify({
      sender: { email: SENDER_EMAIL, name: SENDER_NAME },
      to: [{ email: to.email, name: to.name ?? undefined }],
      subject,
      htmlContent: html,
    }),
  });
  if (!res.ok) console.error("Brevo error", res.status, await res.text());
  return res.ok;
}

const esc = (s: string) =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

function layout(lang: Lang, title: string, bodyHtml: string): string {
  const dir = lang === "ar" ? "rtl" : "ltr";
  const footer = lang === "ar"
    ? "مش عايز توصلك إيميلات؟ اقفلها من التطبيق: حسابي ← إشعارات الإيميل."
    : "Don't want these emails? Turn them off in the app: Account → Email notifications.";
  return `<!DOCTYPE html><html dir="${dir}" lang="${lang}"><body style="margin:0;background:#f6f5f2;font-family:Tahoma,Arial,sans-serif;color:#1b1f24">
  <table width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:24px 12px">
    <table width="100%" style="max-width:520px;background:#fff;border-radius:14px;overflow:hidden" cellpadding="0" cellspacing="0">
      <tr><td style="background:#e8590c;color:#fff;padding:18px 24px;font-size:22px;font-weight:bold">قطعتك · Qetaatak</td></tr>
      <tr><td style="padding:24px;text-align:${lang === "ar" ? "right" : "left"};line-height:1.8">
        <h2 style="margin:0 0 12px;font-size:20px">${title}</h2>${bodyHtml}
      </td></tr>
      <tr><td style="padding:14px 24px;font-size:12px;color:#888;border-top:1px solid #eee;text-align:${lang === "ar" ? "right" : "left"}">${footer}</td></tr>
    </table>
  </td></tr></table></body></html>`;
}

const langOf = (r: Recipient): Lang => (r.locale === "en" ? "en" : "ar");
const hello = (lang: Lang, name: string | null) =>
  lang === "ar" ? `أهلاً ${esc(name ?? "")} 👋` : `Hi ${esc(name ?? "there")} 👋`;

// ---------------------------------------------------------------- handlers

async function welcome(userId: string) {
  const { data: u, error } = await supabase.auth.admin.getUserById(userId);
  if (error || !u.user?.email) return { sent: 0 };
  const { data: p } = await supabase.from("profiles").select("name, locale").eq("id", userId).single();
  const r: Recipient = { email: u.user.email, name: p?.name ?? null, locale: p?.locale ?? "ar" };
  const lang = langOf(r);
  const html = lang === "ar"
    ? `<p>نورتنا في <b>قطعتك</b>! دلوقتي تقدر:</p>
       <ul><li>تدوّر على أي قطعة غيار، جديدة أو مستعملة</li>
       <li>تنزّل قطع عربيتك وتبيعها في دقيقة</li>
       <li>تعمل تنبيه 🔔 لأي قطعة مش لاقيها، وأول ما حد ينزّلها نبعتلك</li></ul>`
    : `<p>Welcome to <b>Qetaatak</b>! You can now:</p>
       <ul><li>Search for any spare part, new or used</li>
       <li>List your own parts for sale in a minute</li>
       <li>Set a 🔔 alert for a part you can't find, and we'll email you when it's posted</li></ul>`;
  const ok = await sendEmail(r, lang === "ar" ? "أهلاً بيك في قطعتك 🚗" : "Welcome to Qetaatak 🚗",
    layout(lang, hello(lang, r.name), html));
  return { sent: ok ? 1 : 0 };
}

async function newListing(listingId: number) {
  const { data: l } = await supabase
    .from("listings")
    .select("title, price, condition, governorate")
    .eq("id", listingId)
    .single();
  if (!l) return { sent: 0 };
  const { data: matches, error } = await supabase.rpc("matching_searches", { p_listing_id: listingId });
  if (error) throw error;

  let sent = 0;
  for (const m of (matches ?? []) as Recipient[]) {
    const lang = langOf(m);
    const price = new Intl.NumberFormat(lang === "ar" ? "ar-EG" : "en-US").format(l.price);
    const cond = l.condition === "new" ? (lang === "ar" ? "جديد" : "New") : (lang === "ar" ? "مستعمل" : "Used");
    const html = lang === "ar"
      ? `<p>القطعة اللي كنت بتدوّر عليها نزلت دلوقتي 🎉</p>
         <p style="background:#fff4ec;border-radius:10px;padding:12px 16px"><b>${esc(l.title)}</b><br>
         ${price} ج.م · ${cond}</p>
         <p>افتح تطبيق قطعتك وكلّم البايع قبل ما حد يسبقك.</p>`
      : `<p>A part matching your alert was just posted 🎉</p>
         <p style="background:#fff4ec;border-radius:10px;padding:12px 16px"><b>${esc(l.title)}</b><br>
         EGP ${price} · ${cond}</p>
         <p>Open the Qetaatak app and contact the seller before someone else does.</p>`;
    const subject = lang === "ar" ? `🔔 نزلت: ${l.title}` : `🔔 Now available: ${l.title}`;
    if (await sendEmail(m, subject, layout(lang, hello(lang, m.name), html))) sent++;
  }
  return { sent };
}

async function inactive() {
  const { data: users, error } = await supabase.rpc("inactive_users", { p_days: INACTIVE_DAYS, p_limit: 250 });
  if (error) throw error;

  const { count } = await supabase
    .from("listings")
    .select("id", { count: "exact", head: true })
    .eq("status", "active")
    .gte("created_at", new Date(Date.now() - INACTIVE_DAYS * 86400000).toISOString());

  let sent = 0;
  for (const u of (users ?? []) as (Recipient & { user_id: string })[]) {
    const lang = langOf(u);
    const n = count ?? 0;
    const html = lang === "ar"
      ? `<p>وحشتنا! ${n > 0 ? `نزل <b>${n}</b> إعلان جديد من آخر مرة دخلت.` : "فيه قطع جديدة بتنزل كل يوم."}</p>
         <p>ادخل شوف يمكن القطعة اللي محتاجها موجودة، أو نزّل قطعة مش محتاجها وبيعها.</p>`
      : `<p>We miss you! ${n > 0 ? `<b>${n}</b> new listings were posted since your last visit.` : "New parts are posted every day."}</p>
         <p>Take a look, the part you need might be there. Or list a part you no longer need.</p>`;
    const ok = await sendEmail(u, lang === "ar" ? "فيه قطع جديدة مستنياك 👀" : "New parts are waiting for you 👀",
      layout(lang, hello(lang, u.name), html));
    if (ok) {
      sent++;
      await supabase.from("profiles").update({ last_reminded_at: new Date().toISOString() }).eq("id", u.user_id);
    }
  }
  return { sent };
}

/** Tells the admin that a seller asked to feature a listing. */
async function featureRequest(requestId: number) {
  const { data: r } = await supabase
    .from("feature_requests")
    .select("id, days, user_id, listing_id, listings(title, price)")
    .eq("id", requestId)
    .single();
  if (!r) return { sent: 0 };
  const { data: u } = await supabase.auth.admin.getUserById(r.user_id);
  const { data: p } = await supabase.from("profiles").select("name, phone").eq("id", r.user_id).single();
  // deno-lint-ignore no-explicit-any
  const listing = (r as any).listings as { title: string; price: number } | null;
  const html = `<p>طلب إعلان مميز جديد:</p>
    <ul>
      <li>الإعلان: <b>${esc(listing?.title ?? "")}</b> (رقم ${r.listing_id})</li>
      <li>المدة: ${r.days} يوم</li>
      <li>البايع: ${esc(p?.name ?? "")} – ${esc(u?.user?.email ?? "")} – ${esc(p?.phone ?? "مفيش رقم")}</li>
    </ul>
    <p>بعد ما البايع يدفع، شغّل في Supabase SQL Editor:</p>
    <p style="direction:ltr;text-align:left;background:#f1f3f5;padding:10px;border-radius:8px;font-family:monospace">select private.activate_feature(${r.id});</p>`;
  const ok = await sendEmail({ email: ADMIN_EMAIL, name: "Admin", locale: "ar" },
    `⭐ طلب إعلان مميز (${r.days} يوم) – ${listing?.title ?? ""}`, layout("ar", "طلب إعلان مميز", html));
  return { sent: ok ? 1 : 0 };
}

// ---------------------------------------------------------------- entry

Deno.serve(async (req) => {
  if (!NOTIFY_SECRET || req.headers.get("x-notify-secret") !== NOTIFY_SECRET) {
    return new Response("forbidden", { status: 403 });
  }
  try {
    const body = await req.json();
    let result;
    switch (body.type) {
      case "welcome":
        result = await welcome(body.user_id);
        break;
      case "new_listing":
        result = await newListing(Number(body.listing_id));
        break;
      case "inactive":
        result = await inactive();
        break;
      case "feature_request":
        result = await featureRequest(Number(body.request_id));
        break;
      default:
        return new Response("unknown type", { status: 400 });
    }
    return Response.json(result);
  } catch (e) {
    console.error(e);
    return new Response(String(e), { status: 500 });
  }
});
