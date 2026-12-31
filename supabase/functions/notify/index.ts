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
import { deliverCouponPush, type CouponLang } from "./coupon_push.ts";
import { channelCoupons, channelCouponBlocks, splitChannelBlocks } from "../_shared/channel_deals.ts";
import { fetchRetry } from "../_shared/http.ts";
import { apnsReady, sendVoip } from "../_shared/apns.ts";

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

// From the qetaatak.com domain; the old personal address only if the domain senders are refused.
const FROM_ADDRESSES = [Deno.env.get("DOMAIN_SENDER_EMAIL") ?? "no-reply@qetaatak.com", "partners@qetaatak.com", SENDER_EMAIL]
  .filter((s, i, a) => s && a.indexOf(s) === i);

async function sendEmail(to: Recipient, subject: string, html: string): Promise<boolean> {
  for (const from of FROM_ADDRESSES) {
    const res = await fetchRetry("https://api.brevo.com/v3/smtp/email", {
      method: "POST",
      headers: { "api-key": BREVO_API_KEY, "content-type": "application/json", accept: "application/json" },
      body: JSON.stringify({
        sender: { email: from, name: SENDER_NAME },
        replyTo: { email: "partners@qetaatak.com", name: SENDER_NAME },
        to: [{ email: to.email, name: to.name ?? undefined }],
        subject,
        htmlContent: html,
      }),
    });
    if (res.ok) return true;
    console.error("Brevo error", from, res.status, await res.text());
    if (res.status !== 400 && res.status !== 403) return false; // only a refused sender is worth another try
  }
  return false;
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
  const { data: pr } = await supabase.from("profiles").select("invite_code").eq("id", userId).single();
  const code = String(pr?.invite_code ?? "");
  const inviteLink = code ? `https://qetaatak.com/i/${code}` : "https://qetaatak.com";
  const btn = (href: string, label: string) =>
    `<p style="text-align:center;margin:22px 0"><a href="${href}" style="background:#E8590C;color:#fff;text-decoration:none;padding:12px 22px;border-radius:12px;font-weight:800">${label}</a></p>`;
  const html = lang === "ar"
    ? `<p>نورتنا في <b>قطعتك</b>! المكان اللي تبيع وتشتري وتطلب فيه أي حاجة في مصر، ببلاش.</p>
       <p><b>أهم الأقسام:</b></p>
       <ul>
         <li>🚗 عربيات وقطع غيار</li>
         <li>📱 موبايلات وإلكترونيات وأجهزة منزلية</li>
         <li>🏠 عقارات، وأثاث وفرش</li>
         <li>👗 أزياء وموضة، وعناية وجمال، وأطفال</li>
         <li>💼 وظائف، وتعليم وكورسات</li>
         <li>🛠️ خدمات وصنايعية، وساعدني في منطقتي</li>
         <li>🚙 مشاوير وتوصيل، وخروجات ورحلات، وسفر وتذاكر</li>
         <li>🐾 حيوانات أليفة، ورعاية الحيوانات وأنت مسافر</li>
         <li>🍲 أكل بيتي، وفواكه وخضار، ولحوم وألبان</li>
         <li>🎁 ببلاش، وعروض وخصومات</li>
       </ul>
       <p><b>وكمان تقدر:</b></p>
       <ul>
         <li>تنزّل إعلانك ببلاش في دقيقة، بيع أو طلب</li>
         <li>تقارن أسعار المتاجر الكبيرة مع إعلانات الناس في بحث واحد</li>
         <li>تعمل تنبيه 🔔 لأي حاجة بتدور عليها، وأول ما تنزل نبعتلك</li>
         <li>تكلّم البايع شات من غير ما تدي رقمك</li>
       </ul>
       <p>🎁 <b>عرض ليك:</b> ادعي 3 من أصحابك باللينك بتاعك، وانزل أول بوست، ونفعّلك <b>متجر موثّق مجاناً</b> وتبقى "شريك قطعتك" دايماً.</p>
       ${btn(inviteLink, "لينك الدعوة بتاعك")}
       <p style="color:#666">ولو عندك أي سؤال، افتح الرسايل في الأبلكيشن وكلّم "قطعتك" مباشرة.</p>`
    : `<p>Welcome to <b>Qetaatak</b>, the place to buy, sell and ask for anything in Egypt, free.</p>
       <p><b>Main sections:</b> vehicles &amp; parts, phones &amp; electronics, home appliances, real estate, furniture,
       fashion, jobs, lessons, services, help nearby, rides, trips, travel, pets &amp; pet care, home food, free stuff and deals.</p>
       <ul>
         <li>Post an ad for free in a minute, selling or asking</li>
         <li>Compare big-store prices with people's ads in one search</li>
         <li>Set a 🔔 alert and we tell you as soon as it's posted</li>
         <li>Chat with sellers without sharing your number</li>
       </ul>
       <p>🎁 <b>Offer:</b> invite 3 friends with your link and post your first ad, and we open a <b>free verified store</b> for you.</p>
       ${btn(inviteLink, "Your invite link")}`;
  const ok = await sendEmail(r, lang === "ar" ? "أهلاً بيك في قطعتك 👋" : "Welcome to Qetaatak 👋",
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
  for (const m of (matches ?? []) as (Recipient & { user_id: string })[]) {
    const lang = langOf(m);
    const price = new Intl.NumberFormat(lang === "ar" ? "ar-EG" : "en-US").format(l.price);
    const cond = l.condition === "new" ? (lang === "ar" ? "جديد" : "New") : (lang === "ar" ? "مستعمل" : "Used");
    const html = lang === "ar"
      ? `<p>الحاجة اللي كنت بتدوّر عليها نزلت دلوقتي 🎉</p>
         <p style="background:#fff4ec;border-radius:10px;padding:12px 16px"><b>${esc(l.title)}</b><br>
         ${price} ج.م · ${cond}</p>
         <p>افتح تطبيق قطعتك وكلّم البايع قبل ما حد يسبقك.</p>`
      : `<p>Something matching your alert was just posted 🎉</p>
         <p style="background:#fff4ec;border-radius:10px;padding:12px 16px"><b>${esc(l.title)}</b><br>
         EGP ${price} · ${cond}</p>
         <p>Open the Qetaatak app and contact the seller before someone else does.</p>`;
    const subject = lang === "ar" ? `🔔 نزلت: ${l.title}` : `🔔 Now available: ${l.title}`;
    if (await sendEmail(m, subject, layout(lang, hello(lang, m.name), html))) sent++;
    await sendPush(m.user_id, subject, lang === "ar" ? "افتح التطبيق وكلّم البايع" : "Open the app to contact the seller",
      { type: "listing", listing_id: String(listingId) });
  }

  // Fits a car in someone's garage, or posted by a seller they follow → push.
  const { data: full } = await supabase.from("listings").select("seller_id").eq("id", listingId).single();
  const notified = new Set<string>(((matches ?? []) as { user_id: string }[]).map((m) => m.user_id));
  const data = { type: "listing", listing_id: String(listingId) };
  const { data: garage } = await supabase.rpc("garage_matches", { p_listing_id: listingId });
  for (const g of (garage ?? []) as { user_id: string }[]) {
    if (notified.has(g.user_id)) continue;
    notified.add(g.user_id);
    if (await sendPush(g.user_id, "🚗 قطعة تركب على عربيتك", l.title, data) > 0) sent++;
  }
  if (full?.seller_id) {
    const { data: seller } = await supabase.from("profiles").select("name, store_name, is_store").eq("id", full.seller_id).single();
    const who = (seller?.is_store && seller?.store_name) ? seller.store_name : (seller?.name ?? "");
    const { data: fans } = await supabase.rpc("follower_ids", { p_seller: full.seller_id });
    for (const f of (fans ?? []) as { user_id: string }[]) {
      if (notified.has(f.user_id)) continue;
      notified.add(f.user_id);
      if (await sendPush(f.user_id, `🆕 ${who} نزّل إعلان جديد`, l.title, data) > 0) sent++;
    }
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
      ? `<p>وحشتنا! ${n > 0 ? `نزل <b>${n}</b> إعلان جديد من آخر مرة دخلت.` : "فيه إعلانات جديدة بتنزل كل يوم."}</p>
         <p>ادخل شوف يمكن اللي محتاجه موجود، أو نزّل حاجة مش محتاجها وبيعها.</p>`
      : `<p>We miss you! ${n > 0 ? `<b>${n}</b> new listings were posted since your last visit.` : "New listings are posted every day."}</p>
         <p>Take a look, what you need might be there. Or sell something you no longer need.</p>`;
    const ok = await sendEmail(u, lang === "ar" ? "فيه إعلانات جديدة مستنياك 👀" : "New listings are waiting for you 👀",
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
  const { data: p0 } = await supabase.from("profiles").select("name").eq("id", r.user_id).single();
  const { data: pp } = await supabase.from("profile_private").select("phone").eq("user_id", r.user_id).maybeSingle();
  const p = { name: p0?.name ?? null, phone: pp?.phone ?? null };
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


/** Tells the admin that a seller asked for a bump pack (5 bumps for 30 EGP). */
async function bumpRequest(requestId: number) {
  const { data: r } = await supabase.from("bump_requests").select("id, user_id, pack, price").eq("id", requestId).maybeSingle();
  if (!r) return { sent: 0 };
  const { data: u } = await supabase.auth.admin.getUserById(r.user_id);
  const { data: p0 } = await supabase.from("profiles").select("name").eq("id", r.user_id).maybeSingle();
  const { data: pp } = await supabase.from("profile_private").select("phone").eq("user_id", r.user_id).maybeSingle();
  const html = `<p>طلب باقة رفع جديد: ${r.pack} مرات — ${r.price} ج</p>
    <ul><li>البايع: ${esc(p0?.name ?? "")} – ${esc(u?.user?.email ?? "")} – ${esc(pp?.phone ?? "مفيش رقم")}</li></ul>
    <p>بعد الدفع: افتح محادثة الدعم مع البايع في التطبيق واضغط زرار «+5 رفع».</p>`;
  const ok = await sendEmail({ email: ADMIN_EMAIL, name: "Admin", locale: "ar" },
    `⬆️ طلب باقة رفع – ${p0?.name ?? ""}`, layout("ar", "طلب باقة رفع", html));
  return { sent: ok ? 1 : 0 };
}

// ---------------------------------------------------------------- push (Firebase Cloud Messaging)

type ServiceAccount = { client_email: string; private_key: string; project_id: string };
let fcmToken: { value: string; expires: number } | null = null;

function serviceAccount(): ServiceAccount | null {
  const b64 = Deno.env.get("FCM_SERVICE_ACCOUNT_B64");
  if (!b64) return null;
  try {
    return JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(b64), (c) => c.charCodeAt(0))));
  } catch {
    return null;
  }
}

const b64url = (data: ArrayBuffer | string) =>
  btoa(typeof data === "string" ? data : String.fromCharCode(...new Uint8Array(data)))
    .replace(/=+$/, "").replace(/\+/g, "-").replace(/\//g, "_");

/** OAuth token for FCM, made from the service account (JWT signed with its private key). */
async function fcmAccessToken(sa: ServiceAccount): Promise<string | null> {
  if (fcmToken && fcmToken.expires > Date.now() + 60_000) return fcmToken.value;
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`));
  const res = await fetchRetry("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${header}.${claims}.${b64url(sig)}`,
    }),
  });
  if (!res.ok) {
    console.error("FCM token error", res.status, await res.text());
    return null;
  }
  const json = await res.json();
  fcmToken = { value: json.access_token, expires: Date.now() + json.expires_in * 1000 };
  return fcmToken.value;
}

/** Sends a push notification to every device of a user. Returns how many were delivered. */
/** Keeps the notification in the bell tab (one per chat / support thread while unread). */
async function storeNotification(userId: string, title: string, body: string, data: Record<string, string>) {
  const group = data.type === "chat" ? `chat:${data.conversation_id}`
    : data.type === "support" ? "support"
    : data.type === "admin_support" ? `admin_support:${data.user_id}`
    : data.group ?? null;
  const { error } = await supabase.rpc("notify_store", {
    p_user: userId, p_title: title, p_body: body, p_data: data, p_group: group,
  });
  if (error) console.error("notify_store", error.message);
}

async function sendPush(userId: string, title: string, body: string, data: Record<string, string>, store = true): Promise<number> {
  if (store) await storeNotification(userId, title, body, data);
  const sa = serviceAccount();
  if (!sa) return 0;
  const { data: devices } = await supabase.from("device_tokens").select("token").eq("user_id", userId);
  if (!devices?.length) return 0;
  const access = await fcmAccessToken(sa);
  if (!access) return 0;
  let sent = 0;
  for (const d of devices) {
    try {
      const res = await fetchRetry(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: "POST",
        signal: AbortSignal.timeout(10000),
        headers: { authorization: `Bearer ${access}`, "content-type": "application/json" },
        body: JSON.stringify({
          message: {
            token: d.token,
            notification: { title, body },
            data,
            android: { priority: "high", notification: { sound: "default", channel_id: "qetaatak_default", visibility: "PRIVATE" } },
            apns: { payload: { aps: { sound: "default" } } },
          },
        }),
      });
      if (res.ok) {
        sent++;
      } else {
        const error = await res.json().catch(() => ({}));
        const details = error?.error?.details;
        // Only delete a token when FCM explicitly says it is unregistered.
        if (Array.isArray(details) && details.some((detail) => detail.errorCode === "UNREGISTERED")) {
          await supabase.from("device_tokens").delete().eq("token", d.token).eq("user_id", userId);
        } else {
          console.error("FCM send error", res.status, error?.error?.status ?? "");
        }
      }
    } catch (_) {
      console.error("FCM device delivery failed");
    }
  }
  return sent;
}

/** Friday email to the admin with the week's numbers. */
async function weeklyReport(st: Record<string, unknown>) {
  const n = (k: string) => esc(String(st[k] ?? 0));
  const list = (k: string) => {
    const rows = (st[k] as { name: string | null; n: number }[] | undefined) ?? [];
    if (!rows.length) return "<p style='color:#888'>—</p>";
    return "<ol>" + rows.map((r) => `<li>${esc(r.name ?? "—")} <b>(${r.n})</b></li>`).join("") + "</ol>";
  };
  const row = (label: string, k: string) =>
    `<tr><td style="padding:6px 10px;border-bottom:1px solid #eee">${label}</td><td style="padding:6px 10px;border-bottom:1px solid #eee;font-weight:800">${n(k)}</td></tr>`;
  const html = `<p>أرقام آخر 7 أيام في قطعتك:</p>
    <table style="border-collapse:collapse;width:100%">
      ${row("حسابات جديدة", "new_users")}
      ${row("كل الحسابات", "users")}
      ${row("أجهزة أندرويد جديدة", "android_new")}
      ${row("أجهزة أندرويد نشطة", "android_active")}
      ${row("زوار جدد للموقع", "web_new")}
      ${row("منهم من فيسبوك", "web_facebook")}
      ${row("مستخدمين نشطين", "active_users")}
      ${row("إعلانات جديدة", "new_listings")}
      ${row("إعلانات شغالة", "active_listings")}
      ${row("رسايل بين الناس", "messages")}
      ${row("رسايل لقطعتك", "support_in")}
      ${row("اشتركوا بدعوة", "invites")}
      ${row("طلبات مكافآت", "rewards")}
      ${row("طلبات متجر", "store_requests")}
      ${row("عمليات بحث", "searches")}
    </table>
    <h3>أكتر ناس دعوا أصحابهم</h3>${list("top_inviters")}
    <h3>أكتر ناس نزّلوا إعلانات</h3>${list("top_posters")}
    <h3>أكتر الأقسام</h3>${list("top_categories")}
    <h3>أكتر حاجات اتدوّر عليها</h3>${list("top_searches")}`;
  const ok = await sendEmail({ email: ADMIN_EMAIL, name: "Admin", locale: "ar" },
    `📊 تقرير قطعتك الأسبوعي – ${n("new_users")} حساب جديد، ${n("new_listings")} إعلان`,
    layout("ar", "التقرير الأسبوعي", html));
  return { sent: ok ? 1 : 0 };
}

/** The admin wrote to a user as "قطعتك": push to the user. */
async function supportToUser(messageId: number) {
  const { data: m } = await supabase.from("support_messages").select("id, user_id, body").eq("id", messageId).single();
  if (!m) return { sent: 0 };
  const { data: p } = await supabase.from("profiles").select("locale").eq("id", m.user_id).single();
  const title = p?.locale === "en" ? "Qetaatak" : "قطعتك";
  const sent = await sendPush(m.user_id, title, String(m.body).slice(0, 180), { type: "support" });
  return { sent };
}

/** A user wrote back to "قطعتك": push to every admin. */
async function supportToAdmins(messageId: number) {
  const { data: m } = await supabase.from("support_messages").select("id, user_id, body").eq("id", messageId).single();
  if (!m) return { sent: 0 };
  const { data: p } = await supabase.from("profiles").select("name").eq("id", m.user_id).single();
  const { data: admins } = await supabase.from("admins").select("user_id");
  let sent = 0;
  for (const a of admins ?? []) {
    sent += await sendPush(a.user_id, `💬 ${p?.name ?? "مستخدم"} رد على قطعتك`, String(m.body).slice(0, 180),
      { type: "admin_support", user_id: String(m.user_id), name: String(p?.name ?? "") });
  }
  return { sent };
}

/** Push to the other person in a chat when a message arrives. */
async function newMessage(messageId: number) {
  const { data: m } = await supabase
    .from("messages")
    .select("id, body, sender_id, conversation_id, conversations(buyer_id, seller_id, listings(title))")
    .eq("id", messageId)
    .single();
  if (!m) return { sent: 0 };
  // deno-lint-ignore no-explicit-any
  const c = (m as any).conversations as { buyer_id: string; seller_id: string; listings: { title: string } | null };
  if (!c || ![c.buyer_id, c.seller_id].includes(m.sender_id)) return { sent: 0 };
  const to = m.sender_id === c.buyer_id ? c.seller_id : c.buyer_id;
  if (to === m.sender_id) return { sent: 0 };
  const { data: sender } = await supabase.from("profiles").select("name").eq("id", m.sender_id).single();
  const { data: rcpt } = await supabase.from("profiles").select("locale").eq("id", to).single();
  const ar = (rcpt?.locale ?? "ar") !== "en";
  const who = sender?.name ?? (ar ? "حد" : "Someone");
  const title = ar ? `💬 ${who}` : `💬 ${who}`;
  const listing = c.listings?.title ? (ar ? ` • ${c.listings.title}` : ` • ${c.listings.title}`) : "";
  const body = `${String(m.body).slice(0, 120)}${listing}`;
  const sent = await sendPush(to, title, body, { type: "chat", conversation_id: String(m.conversation_id) });
  return { sent };
}

/** Emails the admin when a merchant asks for a store package. */
async function storeRequest(requestId: number) {
  const { data: r } = await supabase.from("store_requests").select("id, store_name, months, user_id").eq("id", requestId).single();
  if (!r) return { sent: 0 };
  const { data: u } = await supabase.auth.admin.getUserById(r.user_id);
  const { data: p0 } = await supabase.from("profiles").select("name").eq("id", r.user_id).single();
  const { data: pp } = await supabase.from("profile_private").select("phone").eq("user_id", r.user_id).maybeSingle();
  const p = { name: p0?.name ?? null, phone: pp?.phone ?? null };
  const html = `<p>طلب اشتراك متجر جديد:</p>
    <ul>
      <li>اسم المتجر: <b>${esc(r.store_name)}</b></li>
      <li>المدة: ${r.months} شهر</li>
      <li>صاحب الطلب: ${esc(p?.name ?? "")} – ${esc(u?.user?.email ?? "")} – ${esc(p?.phone ?? "مفيش رقم")}</li>
    </ul>
    <p>بعد الدفع فعّله من التطبيق: حسابي ← لوحة الأدمن ← الطلبات.</p>`;
  const ok = await sendEmail({ email: ADMIN_EMAIL, name: "Admin", locale: "ar" },
    `🏪 طلب متجر (${r.months} شهر) – ${r.store_name}`, layout("ar", "طلب اشتراك متجر", html));
  return { sent: ok ? 1 : 0 };
}

/** Tells a seller that an admin removed their listing, and why (push + email). */
async function listingRemoved(listingId: number) {
  const { data: l } = await supabase.from("listings").select("id, title, seller_id, removed_reason").eq("id", listingId).single();
  if (!l) return { sent: 0 };
  const { data: p } = await supabase.from("profiles").select("name, locale").eq("id", l.seller_id).single();
  const lang: Lang = p?.locale === "en" ? "en" : "ar";
  const reason = l.removed_reason ?? (lang === "ar" ? "مخالف لشروط النشر" : "It breaks the posting rules");
  const title = lang === "ar" ? "إعلانك اتشال" : "Your listing was removed";
  const pushBody = lang === "ar" ? `"${l.title}" — السبب: ${reason}` : `"${l.title}" — reason: ${reason}`;
  const pushed = await sendPush(l.seller_id, title, pushBody, { type: "listing", listing_id: String(l.id) });

  const { data: u } = await supabase.auth.admin.getUserById(l.seller_id);
  let mailed = false;
  if (u?.user?.email) {
    const html = lang === "ar"
      ? `<p>شيلنا إعلانك <b>${esc(l.title)}</b> من قطعتك.</p><p><b>السبب:</b> ${esc(reason)}</p>
         <p>لو شايف إن ده غلط، رد على الإيميل ده أو كلمنا من التطبيق.</p>`
      : `<p>We removed your listing <b>${esc(l.title)}</b> from Qetaatak.</p><p><b>Reason:</b> ${esc(reason)}</p>
         <p>If you think this is a mistake, reply to this email.</p>`;
    mailed = await sendEmail({ email: u.user.email, name: p?.name ?? null, locale: lang }, title,
      layout(lang, hello(lang, p?.name ?? null), html));
  }
  return { pushed, mailed };
}

/** A new seller posted an ad: tell the admins it waits for review. */
async function reviewNeeded(listingId: number) {
  const { data: l } = await supabase.from("listings").select("id, title").eq("id", listingId).single();
  if (!l) return { sent: 0 };
  const { data: admins } = await supabase.from("profiles").select("id").eq("is_admin", true);
  let sent = 0;
  for (const a of admins ?? []) {
    sent += await sendPush(a.id, "📝 إعلان جديد محتاج مراجعة", l.title, { type: "admin_review", listing_id: String(l.id) });
  }
  return { sent };
}

/** The admin approved a new seller's ad. */
async function listingApproved(listingId: number) {
  const { data: l } = await supabase.from("listings").select("id, title, seller_id").eq("id", listingId).single();
  if (!l) return { sent: 0 };
  const { data: p } = await supabase.from("profiles").select("locale").eq("id", l.seller_id).single();
  const ar = p?.locale !== "en";
  const sent = await sendPush(l.seller_id, ar ? "✅ إعلانك اتنشر" : "✅ Your ad is live",
    ar ? `"${l.title}" بقى ظاهر لكل الناس دلوقتي` : `"${l.title}" is now visible to everyone`,
    { type: "listing", listing_id: String(l.id) });
  return { sent };
}

/** Daily suggestion push: something new they may like, or "what are you looking for today?". */
async function dailyTips() {
  const { data, error } = await supabase.rpc("daily_picks");
  if (error) throw error;
  type Pick = { user_id: string; locale: string; kind: string; listing_id: number | null; title: string | null;
    query: string | null; category_id: number | null };
  const asks = {
    ar: ["بتدور على إيه النهارده؟ 🔎", "فيه حاجة محتاجها؟ دوّر عليها في قطعتك 👀", "عندك حاجة مش محتاجها؟ بيعها في دقيقة 💰"],
    en: ["What are you looking for today? 🔎", "Need something? Search for it on Qetaatak 👀", "Got something you don't need? Sell it in a minute 💰"],
  };
  let sent = 0;
  const done: string[] = [];
  for (const p of (data ?? []) as Pick[]) {
    const ar = p.locale !== "en";
    let title: string, body: string;
    let payload: Record<string, string>;
    if ((p.kind === "listing" || p.kind === "featured") && p.listing_id) {
      title = ar ? (p.kind === "listing" ? "نزل جديد ممكن يعجبك ✨" : "إعلان مميز النهارده ⭐") :
        (p.kind === "listing" ? "Something new you may like ✨" : "Today's featured listing ⭐");
      body = p.title ?? "";
      payload = { type: "listing", listing_id: String(p.listing_id) };
    } else if (p.kind === "search" && (p.query || p.category_id)) {
      title = ar ? "لسه بتدور؟ 🔎" : "Still looking? 🔎";
      body = p.query ? (ar ? `شوف الجديد في "${p.query}"` : `See what's new for "${p.query}"`)
        : (ar ? "فيه إعلانات جديدة في القسم اللي كنت بتدور فيه" : "New listings in the category you were browsing");
      payload = { type: "search", q: p.query ?? "", category_id: p.category_id ? String(p.category_id) : "" };
    } else {
      const list = ar ? asks.ar : asks.en;
      title = ar ? "قطعتك" : "Qetaatak";
      body = list[new Date().getDate() % list.length];
      payload = { type: "home" };
    }
    if (await sendPush(p.user_id, title, body, payload) > 0) sent++;
    done.push(p.user_id);
  }
  for (let i = 0; i < done.length; i += 500) {
    await supabase.rpc("mark_tipped", { p_users: done.slice(i, i + 500) });
  }
  return { users: done.length, sent };
}

/** Price went down → push to everyone who saved the listing. */
async function priceDrop(listingId: number, oldPrice: number) {
  const { data: l } = await supabase.from("listings").select("id, title, price, seller_id").eq("id", listingId).single();
  if (!l) return { sent: 0 };
  const { data: favs } = await supabase.from("favorites").select("user_id").eq("listing_id", listingId);
  let sent = 0;
  for (const f of favs ?? []) {
    if (f.user_id === l.seller_id) continue;
    const { data: p } = await supabase.from("profiles").select("locale").eq("id", f.user_id).single();
    const ar = p?.locale !== "en";
    const fmt = (n: number) => Math.round(n).toLocaleString("en-US");
    sent += await sendPush(
      f.user_id,
      ar ? "السعر نزل 🔻" : "Price dropped 🔻",
      ar ? `${l.title}: ${fmt(Number(l.price))} بدل ${fmt(oldPrice)} جنيه` : `${l.title}: EGP ${fmt(Number(l.price))} (was ${fmt(oldPrice)})`,
      { type: "listing", listing_id: String(l.id) },
    ) > 0 ? 1 : 0;
  }
  return { sent };
}

/** Deletes photos that no listing, profile or chat uses any more (runs every night). */
async function cleanupPhotos() {
  const { data, error } = await supabase.rpc("orphan_photos");
  if (error) throw error;
  const names = ((data ?? []) as { name: string }[]).map((r) => r.name);
  if (names.length) {
    const { error: e } = await supabase.storage.from("listing-images").remove(names);
    if (e) throw e;
  }
  return { removed: names.length };
}

/** Push to an FCM topic condition, e.g. "'news_ar' in topics". */
async function sendTopic(condition: string, title: string, body: string, data: Record<string, string>): Promise<boolean> {
  const sa = serviceAccount();
  if (!sa) return false;
  const access = await fcmAccessToken(sa);
  if (!access) return false;
  const res = await fetchRetry(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
    method: "POST",
    headers: { authorization: `Bearer ${access}`, "content-type": "application/json" },
    body: JSON.stringify({
      message: {
        condition,
        notification: { title, body },
        data,
        android: { priority: "high", notification: { sound: "default", channel_id: "qetaatak_default" } },
      },
    }),
  });
  if (!res.ok) console.error("FCM topic error", condition, res.status, await res.text());
  return res.ok;
}

async function couponPush() {
  const claim = async (lang: CouponLang): Promise<number[]> => {
    const { data, error } = await supabase.rpc("claim_coupon_push", { p_lang: lang });
    if (error) throw error;
    return data ?? [];
  };
  const finish = async (lang: CouponLang, ids: number[], sent: boolean) => {
    const { error } = await supabase.rpc("finish_coupon_push", {
      p_lang: lang, p_ids: ids, p_sent: sent,
    });
    if (error) throw error;
  };
  // An error in one language must not block the other.
  const results = await Promise.allSettled(
    (["ar", "en"] as const).map((lang) => deliverCouponPush(lang, claim, finish, sendTopic)),
  );
  if (results.some((result) => result.status === "rejected")) {
    console.error("Coupon notification dispatch failed", results);
    throw new Error("Coupon dispatch failed; see logs");
  }
  return results;
}

type DailyPush = { id: number; title_ar: string; body_ar: string; title_en: string | null; body_en: string | null; action: string };

/** The next message of an audience: the one sent longest ago (never-sent first). */
async function nextDaily(audience: "all" | "guests"): Promise<DailyPush | null> {
  const { data } = await supabase.from("daily_pushes")
    .select("id, title_ar, body_ar, title_en, body_en, action")
    .eq("active", true).eq("audience", audience)
    .order("last_sent_at", { ascending: true, nullsFirst: true }).order("sort").limit(1);
  return (data?.[0] as DailyPush) ?? null;
}

async function markSent(m: DailyPush) {
  const { data } = await supabase.from("daily_pushes").select("sent_count").eq("id", m.id).maybeSingle();
  await supabase.from("daily_pushes")
    .update({ last_sent_at: new Date().toISOString(), sent_count: (data?.sent_count ?? 0) + 1 }).eq("id", m.id);
}

/** Pushes m in Arabic and English to the given topic conditions ({lang} is replaced). */
async function pushBoth(m: DailyPush, condition: string) {
  const data = { type: "open", screen: m.action };
  const ar = await sendTopic(condition.replaceAll("{lang}", "ar"), m.title_ar, m.body_ar, data);
  const en = await sendTopic(condition.replaceAll("{lang}", "en"), m.title_en || m.title_ar, m.body_en || m.body_ar, data);
  return ar || en;
}

/**
 * One notification a day for everybody with the app (logged in or not).
 * Every other day, logged-out people get an "create an account" message instead.
 */
async function dailyPush() {
  const day = Math.floor(Date.now() / 86_400_000);
  const all = await nextDaily("all");
  const guest = day % 2 === 0 ? await nextDaily("guests") : null;
  const out: Record<string, unknown> = {};
  if (guest) {
    out.guests = await pushBoth(guest, "'guests_{lang}' in topics");
    if (out.guests) await markSent(guest);
    if (all) {
      out.all = await pushBoth(all, "'news_{lang}' in topics && !('guests_{lang}' in topics)");
      if (out.all) await markSent(all);
    }
  } else if (all) {
    out.all = await pushBoth(all, "'news_{lang}' in topics");
    if (out.all) await markSent(all);
  }
  return out;
}

/** Admin message to everybody with the app. */
async function broadcast(title: string, body: string, extra?: Record<string, unknown>, stored = false) {
  const { data } = await supabase.from("device_tokens").select("user_id");
  const users = [...new Set((data ?? []).map((d: { user_id: string }) => d.user_id))];
  const payload: Record<string, string> = { type: "home" };
  if (extra) for (const [k, v] of Object.entries(extra)) payload[k] = String(v);
  let sent = 0;
  for (const u of users) {
    if (await sendPush(u, title || "قطعتك", body, payload, !stored) > 0) sent++;
  }
  return { users: users.length, sent };
}

/** A friend signed up with your invite link. */
async function localeOf(userId: string): Promise<"ar" | "en"> {
  const { data } = await supabase.from("profiles").select("locale").eq("id", userId).maybeSingle();
  return data?.locale === "en" ? "en" : "ar";
}

async function inviteJoined(userId: string, name: string) {
  const en = (await localeOf(userId)) === "en";
  const who = name?.trim() || (en ? "Your friend" : "صاحبك");
  const sent = en
    ? await sendPush(userId, "🎉 A friend joined with your invite",
      `${who} signed up with your invite link and you earned 50 points. Keep going for the free store!`, { type: "points" })
    : await sendPush(userId, "🎉 صاحبك سجّل بدعوتك",
      `${who} اشترك في قطعتك بلينك الدعوة بتاعك، وكسبت 50 نقطة. كمّل وخد المتجر المجاني!`, { type: "points" });
  return { sent };
}

/** Someone saved your ad. */
async function favoriteAdded(listingId: number) {
  const { data: l } = await supabase.from("listings").select("id, title, seller_id").eq("id", listingId).single();
  if (!l) return { sent: 0 };
  const en = (await localeOf(l.seller_id)) === "en";
  const t = String(l.title).slice(0, 60);
  const sent = await sendPush(l.seller_id, en ? "❤️ Someone saved your ad" : "❤️ حد حفظ إعلانك",
    en ? `Someone liked "${t}" and saved it. Reply fast if they message you!` : `"${t}" عجب حد وحفظه. رد بسرعة لو كلّمك!`,
    { type: "listing", listing_id: String(l.id), group: `fav:${l.id}` });
  return { sent };
}

/** CV Match: someone applied to a hiring ad. Tapping opens the ad, where the owner sees the applicants. */
async function jobApplication(b: Record<string, unknown>) {
  const listingId = Number(b.listing_id);
  const { data: l } = await supabase.from("listings").select("id, title, seller_id").eq("id", listingId).single();
  if (!l) return { sent: 0 };
  const en = (await localeOf(l.seller_id)) === "en";
  const t = String(l.title).slice(0, 60);
  const who = String(b.name ?? "").slice(0, 40);
  const score = Number(b.score);
  const fit = Number.isFinite(score) && score > 0 ? (en ? ` (${score}% match)` : ` (مناسب ${score}%)`) : "";
  const sent = await sendPush(l.seller_id, en ? "📄 New applicant for your job ad" : "📄 متقدم جديد لإعلان الوظيفة",
    en ? `${who} applied to "${t}"${fit}. Open the ad to see the CV.` : `${who} قدّم على "${t}"${fit}. افتح الإعلان وشوف الـ CV.`,
    { type: "listing", listing_id: String(l.id), group: `apply:${l.id}` });
  return { sent };
}

/** Auctions: the seller hears about each new bid, the previous leader that they were outbid. */
async function bidNotify(b: Record<string, unknown>) {
  const listingId = String(b.listing_id ?? ""), amount = Number(b.amount ?? 0);
  const { data: l } = await supabase.from("listings").select("title").eq("id", listingId).maybeSingle();
  const title = String(l?.title ?? "").slice(0, 60);
  let sent = 0;
  if (b.seller) {
    const en = (await localeOf(String(b.seller))) === "en";
    sent += await sendPush(String(b.seller), en ? `🔨 New bid: ${amount}` : `🔨 مزايدة جديدة: ${amount}`,
      title, { type: "listing", listing_id: listingId, group: `bid:${listingId}` });
  }
  if (b.outbid) {
    const en = (await localeOf(String(b.outbid))) === "en";
    sent += await sendPush(String(b.outbid), en ? `⚠️ Someone bid higher: ${amount}` : `⚠️ حد زايد عليك: ${amount}`,
      en ? `${title} — bid again before it ends` : `${title} — زايد تاني قبل ما المزاد يخلص`, { type: "listing", listing_id: listingId, group: `bid:${listingId}` });
  }
  return { sent };
}

/** A new app feature: tell everyone (in their language); tapping opens the team post. */
async function featureAnnounce(b: Record<string, unknown>) {
  const postId = String(b.post_id ?? "");
  const { data: devices } = await supabase.from("device_tokens").select("user_id").limit(5000);
  const users = [...new Set((devices ?? []).map((d) => d.user_id as string))];
  let sent = 0;
  for (const u of users) {
    const en = (await localeOf(u)) === "en";
    sent += await sendPush(u, String(en ? b.title_en : b.title_ar ?? "").slice(0, 90),
      String(en ? b.body_en : b.body_ar ?? "").slice(0, 140), { type: "post", post_id: postId, group: `feature:${postId}` });
  }
  return { sent, users: users.length };
}

/** "New update on Google Play": everyone, in their language; tapping opens the store page. */
async function updateAnnounce(b: Record<string, unknown>) {
  const { data: devices } = await supabase.from("device_tokens").select("user_id").limit(5000);
  const users = [...new Set((devices ?? []).map((d) => d.user_id as string))];
  let sent = 0;
  for (const u of users) {
    const en = (await localeOf(u)) === "en";
    sent += await sendPush(u, String(en ? b.title_en : b.title_ar ?? "").slice(0, 90),
      String(en ? b.body_en : b.body_ar ?? "").slice(0, 160), { type: "update", group: `update:${b.build ?? ""}` });
  }
  return { sent, users: users.length };
}

/** Incoming voice call: a data-only, high-priority push so the phone rings (CallKit screen) even when the
 *  app is closed — FCM for Android, an Apple VoIP push for iPhones. */
async function pushCall(b: Record<string, unknown>) {
  const userId = String(b.user_id ?? ""), callId = String(b.call_id ?? "");
  if (!userId || !callId) return { sent: 0 };
  const name = String(b.name ?? "").slice(0, 60), avatar = String(b.avatar ?? "");
  const log = (stage: string, detail: string) =>
    supabase.from("call_events").insert({ call_id: callId, stage, detail: detail.slice(0, 300) }).then(() => {}, () => {});
  let sent = 0;
  const notes: string[] = [];

  // iPhones
  const { data: voip } = await supabase.from("voip_tokens").select("token").eq("user_id", userId);
  if (voip?.length) {
    if (!apnsReady()) {
      notes.push(`iphone: ${voip.length} device(s) but the APNs key isn't set`);
    } else {
      for (const v of voip) {
        let r = await sendVoip(v.token, { type: "call", call_id: callId, name, avatar }).catch((e) => String(e).slice(0, 80));
        // A development build's token only works on Apple's sandbox server.
        if (r.includes("BadDeviceToken")) r = await sendVoip(v.token, { type: "call", call_id: callId, name, avatar }, true).catch((e) => String(e).slice(0, 80));
        if (r === "ok") sent++;
        else {
          notes.push(`iphone ${r}`);
          if (r.startsWith("410")) await supabase.from("voip_tokens").delete().eq("token", v.token);
        }
      }
    }
  }

  // Android
  const sa = serviceAccount();
  const { data: devices } = await supabase.from("device_tokens").select("token").eq("user_id", userId).neq("platform", "ios");
  const access = sa && devices?.length ? await fcmAccessToken(sa) : null;
  if (sa && access && devices) {
    for (const d of devices) {
      const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: "POST",
        signal: AbortSignal.timeout(8000),
        headers: { authorization: `Bearer ${access}`, "content-type": "application/json" },
        body: JSON.stringify({ message: {
          token: d.token,
          data: { type: "call", call_id: callId, name, avatar },
          android: { priority: "high", ttl: "40s" },
        } }),
      }).catch((e) => { notes.push(String(e).slice(0, 80)); return null; });
      if (res?.ok) sent++;
      else if (res) notes.push(`${res.status} ${(await res.text()).match(/"status"\s*:\s*"([A-Z_]+)/)?.[1] ?? ""}`.trim());
    }
  }
  const total = (voip?.length ?? 0) + (devices?.length ?? 0);
  if (!total) {
    await log("push_failed", "no push token: the callee hasn't opened the app with notifications on");
    return { sent: 0 };
  }
  await log(sent > 0 ? "push_sent" : "push_failed",
    `${sent}/${total} devices (${voip?.length ?? 0} iphone, ${devices?.length ?? 0} android)${notes.length ? "; " + notes.join(", ") : ""}`);
  return { sent };
}

/** Nobody answered: a normal notification "missed call from …". */
async function callMissed(b: Record<string, unknown>) {
  const userId = String(b.user_id ?? ""), caller = String(b.caller ?? "");
  if (!userId || !caller) return { sent: 0 };
  const { data: p } = await supabase.from("profiles").select("name, store_name").eq("id", caller).maybeSingle();
  const who = String(p?.store_name || p?.name || "").trim() || "حد";
  const en = (await localeOf(userId)) === "en";
  const sent = await sendPush(userId, en ? `📞 Missed call from ${who}` : `📞 مكالمة فائتة من ${who}`,
    en ? "Tap to call back from Qetaatak" : "اضغط ورد عليه من قطعتك", { type: "seller", seller_id: caller, group: `call:${caller}` });
  return { sent };
}

/** Someone you follow wrote a new post. */
async function followersNewPost(b: Record<string, unknown>) {
  const author = String(b.actor ?? ""), postId = String(b.post_id ?? "");
  const { data: rows } = await supabase.from("follows").select("follower_id").eq("seller_id", author).limit(500);
  if (!rows?.length) return { sent: 0 };
  const { data: p } = await supabase.from("profiles").select("name, store_name, is_store").eq("id", author).maybeSingle();
  const who = String((p?.is_store && p?.store_name) || p?.name || "").trim() || "حد بتتابعه";
  const text = String(b.text ?? "").slice(0, 120);
  let sent = 0;
  for (const r of rows) {
    const en = (await localeOf(r.follower_id)) === "en";
    sent += await sendPush(r.follower_id, en ? `📝 New post from ${who}` : `📝 ${who} نزّل بوست جديد`,
      text || (en ? "Open it in the community" : "افتحه في مجتمع قطعتك"), { type: "post", post_id: postId, group: `post:${postId}` });
  }
  return { sent };
}

/** Someone liked or commented on your post in the community. */
async function socialNotify(b: Record<string, unknown>) {
  if (b.kind === "new_post") return await followersNewPost(b);
  const userId = String(b.user_id ?? ""), postId = String(b.post_id ?? "");
  if (!userId || !postId) return { sent: 0 };
  const { data: actor } = await supabase.from("profiles").select("name").eq("id", String(b.actor ?? "")).maybeSingle();
  const who = String(actor?.name ?? "").trim().split(/\s+/)[0] || "حد";
  const en = (await localeOf(userId)) === "en";
  const like = b.kind === "like";
  const title = like ? (en ? `❤️ ${who} liked your post` : `❤️ ${who} عمل لايك لبوستك`)
                     : (en ? `💬 ${who} commented on your post` : `💬 ${who} علّق على بوستك`);
  const body = like ? (en ? "Open the community to see it" : "افتح مجتمع قطعتك وشوف")
                    : String(b.text ?? "").slice(0, 120);
  const sent = await sendPush(userId, title, body, { type: "post", post_id: postId, group: `${like ? "like" : "comment"}:${postId}` });
  return { sent };
}

// ---------------------------------------------------------------- one-off announcement email
/** December update email to every user (once per person; opted-out and banned users skipped). */
// ---------------------------------------------------------------- partner outreach (one intro email per company)

function outreachHtml(lang: Lang, org: string, segment: string): { subject: string; html: string } {
  const site = "https://qetaatak.com";
  const o = esc(org);
  if (lang === "ar") {
    const hook = segment === "health"
      ? "عندنا جمهور بيدوّر يومياً على أسعار التحاليل والأدوية ومنتجات العناية، وبيقارن قبل ما يشتري."
      : "عندنا جمهور بيدوّر يومياً على أقل سعر ويقارن بين المتاجر قبل ما يشتري.";
    return {
      subject: `شراكة إعلانية مع قطعتك — ${org}`,
      html: `<div dir="rtl" style="font-family:Arial,sans-serif;font-size:15px;line-height:1.8;color:#1b2333;max-width:620px">
<p>السادة فريق التسويق في ${o}،</p>
<p>تحية طيبة، معاكم نور جاد من <b>قطعتك (Qetaatak)</b> — منصة سوق ومقارنة أسعار وكوبونات خصم شغالة في مصر والخليج على Android والويب (<a href="${site}">qetaatak.com</a>).</p>
<p>${hook} وحابين نقترح عليكم شراكة بسيطة:</p>
<ul>
<li><b>ظهور مميز</b> لعلامتكم وعروضكم جوه التطبيق والموقع وقنواتنا على تليجرام وواتساب.</li>
<li><b>كود خصم خاص لعملاء قطعتك</b>، فتقدروا تقيسوا كل عميل جالكم من عندنا بالظبط.</li>
<li><b>عمولة على المبيعات أو الحجوزات الفعلية بس</b> — من غير أي تكلفة ثابتة عليكم في البداية.</li>
</ul>
<p>لو عندكم برنامج أفلييت (Admitad أو Impact أو غيره) يسعدنا ننضم ليه مباشرة.</p>
<p>هل ممكن نحدد مكالمة قصيرة 15 دقيقة الأسبوع ده، أو توجّهونا للشخص المسؤول؟</p>
<p>مع خالص التحية،<br><b>نور جاد</b> — مؤسس قطعتك<br>واتساب: <span dir="ltr">+201040056434</span><br><a href="${site}">qetaatak.com</a> · partners@qetaatak.com</p>
<p style="color:#8a97b8;font-size:12px">لو مش مهتمين، يكفي تردّوا بكلمة "لا" ومش هنراسلكم تاني.</p></div>`,
    };
  }
  return {
    subject: `Partnership proposal — Qetaatak × ${org}`,
    html: `<div style="font-family:Arial,sans-serif;font-size:15px;line-height:1.7;color:#1b2333;max-width:620px">
<p>Hello ${o} marketing team,</p>
<p>I'm Nour Gad, founder of <b>Qetaatak</b> — a marketplace, price-comparison and coupons platform serving Egypt and the Gulf on Android and the web (<a href="${site}">qetaatak.com</a>). Our users compare prices across stores every day before they buy.</p>
<p>We'd like to propose a simple, performance-based partnership:</p>
<ul>
<li><b>Featured placement</b> for your brand and offers in our app, website and Telegram/WhatsApp channels.</li>
<li><b>An exclusive discount code</b> for Qetaatak users, so every customer we send is measurable.</li>
<li><b>Commission on actual sales only</b> — no fixed cost to start.</li>
</ul>
<p>If you run an affiliate program (Admitad, Impact, Awin, CJ or in-house), we'd be glad to join it directly.</p>
<p>Could we set up a short 15-minute call, or could you point us to the right person?</p>
<p>Best regards,<br><b>Nour Gad</b> — Founder, Qetaatak<br>WhatsApp: +201040056434<br><a href="${site}">qetaatak.com</a> · partners@qetaatak.com</p>
<p style="color:#8a97b8;font-size:12px">Not interested? Just reply "no" and we won't email again.</p></div>`,
  };
}

async function partnerOutreach(limit = 20) {
  const { data: rows, error } = await supabase.from("partner_outreach")
    .select("id,email,org,lang,segment").is("sent_at", null).limit(Math.min(limit, 40));
  if (error) throw error;
  let sent = 0;
  for (const r of rows ?? []) {
    const lang: Lang = r.lang === "en" ? "en" : "ar";
    const { subject, html } = outreachHtml(lang, String(r.org), String(r.segment ?? ""));
    const res = await fetchRetry("https://api.brevo.com/v3/smtp/email", {
      method: "POST",
      headers: { "api-key": BREVO_API_KEY, "content-type": "application/json", accept: "application/json" },
      body: JSON.stringify({
        sender: { email: "partners@qetaatak.com", name: lang === "ar" ? "نور جاد | قطعتك" : "Nour Gad | Qetaatak" },
        replyTo: { email: "partners@qetaatak.com", name: "Qetaatak Partnerships" },
        to: [{ email: r.email, name: r.org }],
        subject, htmlContent: html,
      }),
    });
    const ok = res.ok;
    if (!ok) console.error("outreach", res.status, await res.text());
    await supabase.from("partner_outreach").update({ sent_at: ok ? new Date().toISOString() : null, status: ok ? "sent" : `error ${res.status}` }).eq("id", r.id);
    if (ok) sent++;
  }
  return { sent, tried: rows?.length ?? 0 };
}

async function decemberUpdateEmail(limit = 280) {
  const campaign = "dec_update_2026";
  const people: { id: string; email: string }[] = [];
  for (let page = 1; page < 50; page++) {
    const { data, error } = await supabase.auth.admin.listUsers({ page, perPage: 1000 });
    if (error) throw error;
    for (const u of data.users) if (u.email) people.push({ id: u.id, email: u.email });
    if (data.users.length < 1000) break;
  }
  const { data: profs } = await supabase.from("profiles").select("id, name, locale, email_opt_out, is_banned");
  const byId = new Map((profs ?? []).map((p: Record<string, unknown>) => [String(p.id), p]));
  const { data: done } = await supabase.from("email_campaign_sends").select("user_id").eq("campaign", campaign);
  const already = new Set((done ?? []).map((d: { user_id: string }) => d.user_id));
  const site = "https://qetaatak.com";
  let sent = 0, skipped = 0;
  for (const u of people) {
    if (sent >= limit) break;
    const p = byId.get(u.id) as Record<string, unknown> | undefined;
    if (!p || p.email_opt_out === true || p.is_banned === true || already.has(u.id)) { skipped++; continue; }
    const lang: Lang = p.locale === "en" ? "en" : "ar";
    const btn = (href: string, text: string) =>
      `<a href="${href}" style="display:inline-block;background:#e8590c;color:#fff;text-decoration:none;padding:10px 18px;border-radius:10px;font-weight:bold;margin:4px 0">${text}</a>`;
    const html = lang === "ar" ? `
      <p>عندنا أخبار حلوة كتير في قطعتك 🎉</p>
      <p><b>🏷️ كوبونات خصم حقيقية اتفعّلت:</b> أكواد شغالة لأمازون وكارفور وطلبات وغيرهم. ادخل التطبيق ← عروض ← كوبونات، انسخ الكود واستخدمه قبل ما العرض يخلص (أغلبها لحد 31 ديسمبر).</p>
      <p><b>📂 أقسام جديدة:</b></p>
      <ul style="padding-inline-start:18px;margin:0 0 12px">
        <li>✈️ سفر وتذاكر: قارن أسعار الطيران والأتوبيسات والقطارات والفنادق</li>
        <li>🏖️ خروجات ورحلات: عروض شركات الرحلات والأنشطة</li>
        <li>🐾 رعاية الحيوانات: حد يرعى أليفك وانت مسافر أو مشغول</li>
        <li>🛠️ ساعدني في منطقتي: تصليح وتركيب وجنينة ومشاوير</li>
        <li>🚗 مشاوير وتوصيل، 💼 وظائف، 🎓 دروس، 🎟️ تذاكر وكوبونات</li>
      </ul>
      <p><b>🎮 ألعاب ببلاش:</b> ٦ ألعاب سريعة جوه قطعتك تتسلّى بيها.</p>
      <p><b>🌐 موقعنا الجديد شغال:</b> افتح قطعتك من أي موبايل أو كمبيوتر على <a href="${site}">qetaatak.com</a></p>
      <p>${btn(site, "افتح قطعتك")}&nbsp; ${btn("https://play.google.com/store/apps/details?id=com.Qetaatak", "حمّل التطبيق")}</p>
      <p>تابعنا عشان العروض والمسابقات الجاية (ومتابعة إنستجرام من التطبيق = 10 نقط 🎁):<br>
      <a href="https://qetaatak.com/instagram">Instagram</a> · <a href="https://qetaatak.com/facebook">Facebook</a> · <a href="https://www.tiktok.com/@qetaatak">TikTok</a> · <a href="https://youtube.com/@qatatak">YouTube</a> · <a href="https://t.me/qetaatak">Telegram</a> · <a href="https://whatsapp.com/channel/0029VbES0mr2P59rgX8GKE1o">WhatsApp</a></p>
      <p>أي سؤال؟ ابعتلنا على <a href="mailto:support@qetaatak.com">support@qetaatak.com</a></p>` : `
      <p>Lots of good news at Qetaatak 🎉</p>
      <p><b>🏷️ Real discount coupons are live:</b> working codes for Amazon, Carrefour, Talabat and more. Open the app → Offers → Coupons, copy a code and use it before it expires (most run until 31 December).</p>
      <p><b>📂 New sections:</b></p>
      <ul style="padding-inline-start:18px;margin:0 0 12px">
        <li>✈️ Travel & tickets: compare flights, buses, trains and hotels</li>
        <li>🏖️ Trips & outings: offers from travel companies and activities</li>
        <li>🐾 Pet care: someone to look after your pet while you're away</li>
        <li>🛠️ Help nearby: repairs, installs, garden and errands</li>
        <li>🚗 Rides, 💼 Jobs, 🎓 Lessons, 🎟️ Tickets & coupons</li>
      </ul>
      <p><b>🎮 Free games:</b> 6 quick games inside Qetaatak.</p>
      <p><b>🌐 Our new website is live:</b> open Qetaatak from any phone or computer at <a href="${site}">qetaatak.com</a></p>
      <p>${btn(site, "Open Qetaatak")}&nbsp; ${btn("https://play.google.com/store/apps/details?id=com.Qetaatak", "Get the app")}</p>
      <p>Follow us for upcoming offers and competitions (following on Instagram from the app = 10 points 🎁):<br>
      <a href="https://qetaatak.com/instagram">Instagram</a> · <a href="https://qetaatak.com/facebook">Facebook</a> · <a href="https://www.tiktok.com/@qetaatak">TikTok</a> · <a href="https://youtube.com/@qatatak">YouTube</a> · <a href="https://t.me/qetaatak">Telegram</a> · <a href="https://whatsapp.com/channel/0029VbES0mr2P59rgX8GKE1o">WhatsApp</a></p>
      <p>Questions? Write to <a href="mailto:support@qetaatak.com">support@qetaatak.com</a></p>`;
    const subject = lang === "ar" ? "🎁 كوبونات خصم حقيقية + أقسام وألعاب جديدة في قطعتك" : "🎁 Real coupons + new sections and games on Qetaatak";
    const { error } = await supabase.from("email_campaign_sends").insert({ campaign, user_id: u.id });
    if (error) { skipped++; continue; } // already sent by a parallel run
    if (await sendEmail({ email: u.email, name: (p.name as string) ?? null, locale: lang }, subject,
      layout(lang, hello(lang, (p.name as string) ?? null), html))) sent++;
    else await supabase.from("email_campaign_sends").delete().eq("campaign", campaign).eq("user_id", u.id);
  }
  return { users: people.length, sent, skipped, remaining: Math.max(0, people.length - skipped - sent) };
}

// ---------------------------------------------------------------- daily deals post / weekly deals email
type Deal = { kind: "coupon" | "drop"; line: string; html: string; url: string };

/** Today's best savings in Egypt: newest coupons and the biggest real price drops (last 2 days). */
async function bestDeals(lang: Lang, coupons = 5, drops = 5): Promise<Deal[]> {
  const now = new Date().toISOString();
  const { data: cs } = await supabase.from("coupons").select("store, title, code, url, region, created_at")
    .eq("active", true).or(`expires_at.is.null,expires_at.gt.${now}`)
    .order("created_at", { ascending: false }).limit(60);
  const here = (cs ?? []).filter((c: Record<string, unknown>) => {
    const r = String(c.region ?? "").toUpperCase();
    return !r || r.split(",").map((x) => x.trim()).includes("EG");
  }).slice(0, coupons);
  const since = new Date(Date.now() - 2 * 86400000).toISOString();
  const { data: ps } = await supabase.from("external_products")
    .select("title, price, previous_price, currency, source, product_url")
    .eq("currency", "EGP").gt("price_dropped_at", since).gt("previous_price", 0).limit(200);
  const best = (ps ?? [])
    .map((p: Record<string, unknown>) => ({ ...p, pct: 1 - Number(p.price) / Number(p.previous_price) }) as Record<string, unknown> & { pct: number })
    .filter((p) => p.pct >= 0.05 && p.pct < 0.9)
    .sort((a, b) => b.pct - a.pct).slice(0, drops);
  const site = "https://qetaatak.com";
  const firstLine = (t: string) => t.split("\n")[lang === "en" && t.includes("\n") ? 1 : 0].trim();
  const out: Deal[] = here.map((c: Record<string, unknown>) => {
    const t = firstLine(String(c.title));
    const code = c.code ? (lang === "ar" ? ` — كود: ${c.code}` : ` — code: ${c.code}`) : "";
    return { kind: "coupon", url: String(c.url ?? site), line: `🏷️ ${c.store}: ${t}${code}`,
      html: `<li><b>${esc(String(c.store))}</b>: ${esc(t)}${c.code ? ` — <code style="background:#fff4e6;padding:1px 6px;border-radius:6px">${esc(String(c.code))}</code>` : ""}</li>` };
  });
  for (const p of best) {
    const pct = Math.round(p.pct * 100);
    const t = String(p.title).slice(0, 70);
    const price = Number(p.price).toLocaleString("en-US"), was = Number(p.previous_price).toLocaleString("en-US");
    out.push({ kind: "drop", url: String(p.product_url),
      line: lang === "ar" ? `📉 ${t} — ${price} ج.م بدل ${was} (-${pct}%) في ${p.source}`
                          : `📉 ${t} — EGP ${price} instead of ${was} (-${pct}%) at ${p.source}`,
      html: `<li><a href="${esc(String(p.product_url))}">${esc(t)}</a> — <b>${price}</b> ${lang === "ar" ? "ج.م بدل" : "EGP instead of"} <s>${was}</s> (-${pct}%) · ${esc(String(p.source))}</li>` });
  }
  return out;
}

/** All active, eligible coupons for Telegram and the WhatsApp channel's admin copy. */
async function dailyChannelPost() {
  const [all, deals] = await Promise.all([channelCoupons(supabase), bestDeals("ar", 0, 5)]);
  const coupons = channelCouponBlocks(all);
  const drops = deals.filter((d) => d.kind === "drop").map((d) => `${d.line}\n${d.url}`);
  if (!coupons.length && !drops.length) return { posted: false, reason: "no deals" };
  const today = new Date();
  const day = today.toLocaleDateString("ar-EG", { timeZone: "Africa/Cairo", weekday: "long", day: "numeric", month: "long" });
  const cairoDate = today.toLocaleDateString("en-CA", { timeZone: "Africa/Cairo" });
  const { count: moreCodes } = await supabase.from("coupons").select("id", { count: "exact", head: true })
    .eq("active", true).or(`expires_at.is.null,expires_at.gt.${today.toISOString()}`);
  const { data: g } = await supabase.from("gold_prices").select("k21, k24").eq("currency", "EGP").maybeSingle();
  const goldLine = g?.k21
    ? `🪙 الدهب النهارده (تقريبي): عيار 21 = ${Math.round(Number(g.k21)).toLocaleString("ar-EG")} ج — عيار 24 = ${Math.round(Number(g.k24)).toLocaleString("ar-EG")} ج\nأول بأول على https://qetaatak.com`
    : null;
  const blocks = [
    `🔥 عروض النهارده من قطعتك — ${day}`,
    ...(goldLine ? [goldLine] : []),
    ...(drops.length ? ["📉 أسعار نزلت فعلاً النهارده:", ...drops] : []),
    ...(coupons.length ? ["🎁 أقوى أكواد الخصم:", ...coupons] : []),
    `🔓 وفيه ${Math.max((moreCodes ?? 0) - coupons.length, 0)} كود تاني لكل الدول، وتنبيه أول ما سعر أي منتج ينزل — في تطبيق قطعتك ببلاش:\nhttps://qetaatak.com/?view=offers`,
    "👈 قارن سعر أي حاجة في كل المتاجر: https://qetaatak.com",
    "📲 التطبيق: https://play.google.com/store/apps/details?id=com.Qetaatak",
    "📣 تليجرام: https://t.me/qetaatak · واتساب: https://whatsapp.com/channel/0029VbES0mr2P59rgX8GKE1o",
  ];
  const messages = splitChannelBlocks(blocks);
  const { error: saveError } = await supabase.from("channel_posts").upsert({ day: cairoDate, text_ar: blocks.join("\n\n") });
  if (saveError) throw saveError;
  const token = Deno.env.get("TELEGRAM_BOT_TOKEN"), chat = Deno.env.get("TELEGRAM_CHANNEL");
  if (!token || !chat) return { posted: false, saved: true, reason: "telegram not configured", deals: coupons.length + drops.length };
  let sent = 0;
  for (const message of messages) {
    if (sent) await new Promise((resolve) => setTimeout(resolve, 1100));
    const r = await fetchRetry(`https://api.telegram.org/bot${token}/sendMessage`, {
      method: "POST", headers: { "content-type": "application/json" },
      body: JSON.stringify({ chat_id: chat, text: message, disable_web_page_preview: true }),
    });
    const body = await r.json().catch(() => ({}));
    if (!r.ok || body.ok !== true) {
      return { posted: false, saved: true, deals: coupons.length + drops.length,
        sent, total: messages.length, telegram: String(body?.description ?? r.status) };
    }
    sent++;
  }
  return { posted: true, saved: true, deals: coupons.length + drops.length, sent, total: messages.length, telegram: "ok" };
}

/** This week's jobs: up to 2 jobs posted on Qetaatak (pinned), then the newest job per popular title. */
type WeekJob = { title: string; company: string | null; location: string | null; url: string; pinned?: boolean; tag?: string };
const GULF_RE = /saudi|riyadh|jeddah|dammam|ksa|uae|dubai|abu dhabi|sharjah|السعودي|الرياض|جد[ةه]|الدمام|الإمارات|دبي|أبوظبي|الشارقة/i;
async function weekJobs(): Promise<{ jobs: WeekJob[]; total: number }> {
  const site = "https://qetaatak.com";
  const out: WeekJob[] = [];
  // Jobs people posted in the app's Jobs section (newest, featured first).
  const { data: cats } = await supabase.from("categories").select("id, parent_id, name_en");
  const root = (cats ?? []).find((c: Record<string, unknown>) => c.name_en === "Jobs" && c.parent_id == null);
  if (root) {
    const ids = new Set<number>([Number(root.id)]);
    for (let grew = true; grew;) {
      grew = false;
      for (const c of cats ?? []) if (c.parent_id != null && ids.has(Number(c.parent_id)) && !ids.has(Number(c.id))) { ids.add(Number(c.id)); grew = true; }
    }
    const { data: own } = await supabase.from("listings").select("id, title, governorate")
      .in("category_id", [...ids]).eq("status", "active")
      .gt("created_at", new Date(Date.now() - 21 * 864e5).toISOString())
      .order("featured_until", { ascending: false, nullsFirst: false }).order("created_at", { ascending: false }).limit(2);
    for (const l of own ?? []) out.push({ title: String(l.title), company: null, location: (l.governorate as string) ?? null, url: `${site}/l/${l.id}`, pinned: true });
  }
  const TOP = ["محاسب", "مبيعات", "خدمة عملاء", "مبرمج", "مهندس مدني", "صيدلي", "ممرض", "سواق", "شغل من البيت", "حديث التخرج", "تسويق", "موارد بشرية"];
  const since = new Date(Date.now() - 12 * 864e5).toISOString();
  const { data: ext } = await supabase.from("external_jobs").select("title, company, location, url, query, updated_at")
    .gt("updated_at", since).order("updated_at", { ascending: false }).limit(1500);
  const rows = (ext ?? []) as Record<string, string | null>[];
  for (const term of TOP) {
    const j = rows.find((r) => r.query === term && !GULF_RE.test(`${r.location ?? ""} ${r.title}`));
    if (j) out.push({ title: String(j.title), company: j.company, location: j.location, url: String(j.url), tag: term });
  }
  const gulf = rows.filter((r) => r.query !== "feed:remote" && GULF_RE.test(`${r.location ?? ""} ${r.title}`)).slice(0, 3);
  for (const j of gulf) out.push({ title: String(j.title), company: j.company, location: j.location, url: String(j.url), tag: "gulf" });
  const remote = rows.find((r) => r.query === "feed:remote");
  if (remote) out.push({ title: String(remote.title), company: remote.company, location: "Remote", url: String(remote.url), tag: "remote" });
  const { count } = await supabase.from("external_jobs").select("id", { count: "exact", head: true });
  return { jobs: out, total: count ?? 0 };
}

function jobLine(j: WeekJob): string {
  const icon = j.pinned ? "⭐" : j.tag === "gulf" ? "🌍" : j.tag === "remote" ? "🏠" : "💼";
  return `${icon} ${j.title.slice(0, 80)}${j.company ? ` — ${j.company.slice(0, 40)}` : ""}${j.location ? ` · ${j.location.slice(0, 30)}` : ""}`;
}

/** Saturday post on the Telegram channel: this week's jobs (saved for the WhatsApp channel's admin copy too). */
async function weeklyJobsPost() {
  const { jobs, total } = await weekJobs();
  if (!jobs.length) return { posted: false, reason: "no jobs" };
  const pinned = jobs.filter((j) => j.pinned), rest = jobs.filter((j) => !j.pinned);
  const blocks = [
    `💼 وظايف الأسبوع من قطعتك`,
    ...(pinned.length ? ["⭐ وظايف منشورة على قطعتك:", ...pinned.map((j) => `${jobLine(j)}\n${j.url}`)] : []),
    "🔎 أحدث الوظايف حسب التخصص:",
    ...rest.map((j) => `${jobLine(j)}\n${j.url}`),
    `📌 وفيه أكتر من ${total.toLocaleString("ar-EG")} وظيفة في مصر والسعودية والإمارات وشغل من البيت — ابحث بالتخصص وفعّل تنبيه الوظايف:\nhttps://qetaatak.com/?view=jobs`,
    "🏢 عندك وظيفة فاضية؟ انشرها ببلاش في قسم الوظايف على قطعتك.",
    "📲 التطبيق: https://play.google.com/store/apps/details?id=com.Qetaatak",
  ];
  const token = Deno.env.get("TELEGRAM_BOT_TOKEN"), chat = Deno.env.get("TELEGRAM_CHANNEL");
  if (!token || !chat) return { posted: false, reason: "telegram not configured", jobs: jobs.length };
  let sent = 0;
  for (const message of splitChannelBlocks(blocks)) {
    if (sent) await new Promise((resolve) => setTimeout(resolve, 1100));
    const r = await fetchRetry(`https://api.telegram.org/bot${token}/sendMessage`, {
      method: "POST", headers: { "content-type": "application/json" },
      body: JSON.stringify({ chat_id: chat, text: message, disable_web_page_preview: true }),
    });
    const body = await r.json().catch(() => ({}));
    if (!r.ok || body.ok !== true) return { posted: false, sent, jobs: jobs.length, telegram: String(body?.description ?? r.status) };
    sent++;
  }
  return { posted: true, sent, jobs: jobs.length, total };
}

/** Friday email: this week's best coupons and price drops, once per person per week. */
async function weeklyDealsEmail(limit = 280) {
  const week = (() => { const d = new Date(); const y = d.getUTCFullYear(); const start = Date.UTC(y, 0, 1);
    return `${y}-${Math.ceil(((d.getTime() - start) / 86400000 + new Date(start).getUTCDay() + 1) / 7)}`; })();
  const campaign = `weekly_deals_${week}`;
  const byLang: Record<Lang, Deal[]> = { ar: await bestDeals("ar", 5, 5), en: await bestDeals("en", 5, 5) };
  const wj = await weekJobs().catch(() => ({ jobs: [] as WeekJob[], total: 0 }));
  if (!byLang.ar.length && !wj.jobs.length) return { sent: 0, reason: "no deals" };
  const jobsHtml = (lang: Lang) => !wj.jobs.length ? "" :
    `<h3 style="margin:18px 0 6px">${lang === "ar" ? "💼 وظايف الأسبوع" : "💼 This week's jobs"}</h3>` +
    `<ul style="padding-inline-start:18px">${wj.jobs.slice(0, 8).map((j) =>
      `<li>${j.pinned ? "⭐ " : ""}<a href="${esc(j.url)}">${esc(j.title.slice(0, 80))}</a>${j.company ? ` — ${esc(j.company.slice(0, 40))}` : ""}${j.location ? ` · ${esc(j.location.slice(0, 30))}` : ""}</li>`).join("")}</ul>` +
    `<p><a href="https://qetaatak.com/?view=jobs">${lang === "ar" ? `كل الوظايف (${wj.total.toLocaleString("ar-EG")}+)` : `All jobs (${wj.total.toLocaleString("en-US")}+)`}</a></p>`;
  const { data: done } = await supabase.from("email_campaign_sends").select("user_id").eq("campaign", campaign);
  const already = new Set((done ?? []).map((d: { user_id: string }) => d.user_id));
  const { data: profs } = await supabase.from("profiles").select("id, name, locale, email_opt_out, is_banned");
  const byId = new Map((profs ?? []).map((p: Record<string, unknown>) => [String(p.id), p]));
  let sent = 0;
  for (let page = 1; page < 50 && sent < limit; page++) {
    const { data, error } = await supabase.auth.admin.listUsers({ page, perPage: 1000 });
    if (error) throw error;
    for (const u of data.users) {
      if (sent >= limit) break;
      const p = byId.get(u.id) as Record<string, unknown> | undefined;
      if (!u.email || !p || p.email_opt_out === true || p.is_banned === true || already.has(u.id)) continue;
      const lang: Lang = p.locale === "en" ? "en" : "ar";
      const list = byLang[lang];
      const html = (lang === "ar"
        ? `<p>دي أحسن عروض الأسبوع اللي لقيناها لك 👇</p>`
        : `<p>Here are the best deals we found this week 👇</p>`) +
        (list.length ? `<ul style="padding-inline-start:18px">${list.map((d) => d.html).join("")}</ul>` : "") +
        jobsHtml(lang) +
        `<p><a href="https://qetaatak.com" style="display:inline-block;background:#e8590c;color:#fff;text-decoration:none;padding:10px 18px;border-radius:10px;font-weight:bold">${lang === "ar" ? "شوف كل العروض وقارن الأسعار" : "See all deals and compare prices"}</a></p>` +
        `<p>${lang === "ar" ? "عروض كل يوم على" : "Daily deals on"} <a href="https://whatsapp.com/channel/0029VbES0mr2P59rgX8GKE1o">WhatsApp</a> · <a href="https://t.me/qetaatak">Telegram</a></p>`;
      const { error: e2 } = await supabase.from("email_campaign_sends").insert({ campaign, user_id: u.id });
      if (e2) continue;
      if (await sendEmail({ email: u.email, name: (p.name as string) ?? null, locale: lang },
        lang === "ar" ? "🔥 أحسن عروض ووظايف الأسبوع في قطعتك" : "🔥 This week's best deals and jobs on Qetaatak",
        layout(lang, hello(lang, (p.name as string) ?? null), html))) sent++;
      else await supabase.from("email_campaign_sends").delete().eq("campaign", campaign).eq("user_id", u.id);
    }
    if (data.users.length < 1000) break;
  }
  return { campaign, sent };
}

// ---------------------------------------------------------------- milestones (rank up, verified, store)
const MILESTONES: Record<string, { ar: [string, string, string[]]; en: [string, string, string[]] }> = {
  bronze: {
    ar: ["🥉 مبروك! بقيت برونزي في قطعتك", "وصلت 100 نقطة وبقيت برونزي.", ["إعلان مميز مجاني لمدة 3 أيام — اطلبه من صفحة النقاط", "شارة 🥉 جنب اسمك في إعلاناتك", "كمّل لـ 300 نقطة وخد متجر موثّق شهر ببلاش"]],
    en: ["🥉 Congrats! You're Bronze on Qetaatak", "You reached 100 points and became Bronze.", ["A free featured ad for 3 days — claim it on the Points page", "A 🥉 badge next to your name", "Reach 300 points for a free verified store for a month"]],
  },
  silver: {
    ar: ["🥈 مبروك! بقيت فضي في قطعتك", "وصلت 300 نقطة وبقيت فضي.", ["متجر موثّق شهر مجاناً — اطلبه من صفحة النقاط", "شارة 🥈 جنب اسمك", "كمّل لـ 700 نقطة وخد متجر 3 شهور ببلاش"]],
    en: ["🥈 Congrats! You're Silver on Qetaatak", "You reached 300 points and became Silver.", ["A verified store free for 1 month — claim it on the Points page", "A 🥈 badge next to your name", "Reach 700 points for 3 free months"]],
  },
  gold: {
    ar: ["🥇 مبروك! بقيت ذهبي في قطعتك", "وصلت 700 نقطة وبقيت ذهبي.", ["متجر موثّق 3 شهور مجاناً — اطلبه من صفحة النقاط", "شارة 🥇 جنب اسمك", "كمّل لـ 1500 نقطة وبقى شريك قطعتك"]],
    en: ["🥇 Congrats! You're Gold on Qetaatak", "You reached 700 points and became Gold.", ["A verified store free for 3 months — claim it on the Points page", "A 🥇 badge next to your name", "Reach 1500 points to become a Qetaatak Partner"]],
  },
  partner: {
    ar: ["💎 مبروك! بقيت شريك قطعتك", "وصلت 1500 نقطة وبقيت من شركاء قطعتك.", ["متجر دايم مجاناً — اطلبه من صفحة النقاط", "أولوية في الظهور لإعلاناتك", "شارة 💎 جنب اسمك"]],
    en: ["💎 Congrats! You're a Qetaatak Partner", "You reached 1500 points and joined our partners.", ["A permanent free store — claim it on the Points page", "Priority placement for your ads", "A 💎 badge next to your name"]],
  },
  verified: {
    ar: ["✅ مبروك! حسابك اتوثّق", "فريق قطعتك وثّق حسابك.", ["علامة التوثيق ✓ جنب اسمك وفي كل إعلاناتك", "المشترين بيثقوا ويكلّموا الحسابات الموثّقة أكتر", "تقدر تطلب متجر وتفتح صفحة متجرك برابط خاص"]],
    en: ["✅ Congrats! Your account is verified", "The Qetaatak team verified your account.", ["A ✓ badge next to your name and on all your ads", "Buyers trust and contact verified accounts more", "You can ask for a store with its own page and link"]],
  },
  phone: {
    ar: ["📱 رقمك اتوثّق", "رقم موبايلك اتأكد.", ["20 نقطة اتضافت لرصيدك", "الناس تقدر تكلمك على الرقم بثقة", "إعلاناتك بتبان أوثق للمشترين"]],
    en: ["📱 Your phone is verified", "Your phone number is confirmed.", ["20 points were added", "People can call you with confidence", "Your ads look more trustworthy"]],
  },
  power_seller: {
    ar: ["🚀 عندك 5 إعلانات على قطعتك — شغلك بيكبر", "واضح إن عندك شغل بيكبر، وده يفرّحنا.", ["لو محتاج موقع لمحلك أو برنامج يرتّب شغلك (مخزون، طلبات، فواتير) أو تطبيق موبايل — فريق قطعتك بيعمله", "رد على رسالتنا في التطبيق (الدعم) وقولنا محتاج إيه، والاستشارة ببلاش", "نماذج من شغلنا: https://nourgad.github.io"]],
    en: ["🚀 You have 5 ads on Qetaatak — your business is growing", "Your business is growing, and we love to see it.", ["Need a website for your shop, software to run it (stock, orders, invoices) or a mobile app? The Qetaatak team builds them", "Reply to our message in the app (Support) and tell us what you need — the first consultation is free", "Our work: https://nourgad.github.io"]],
  },
  store: {
    ar: ["🏪 مبروك! متجرك اتفعّل", "حسابك بقى متجر في قطعتك.", ["صفحة متجر برابط خاص بيك تشاركه مع زباينك", "تقدر ترفع إعلاناتك لفوق كل يوم بدل كل أسبوع", "شارة متجر جنب اسمك وفي إعلاناتك"]],
    en: ["🏪 Congrats! Your store is live", "Your account is now a store on Qetaatak.", ["Your own store page with a link to share", "Bump your ads to the top every day instead of weekly", "A store badge next to your name and ads"]],
  },
};

async function milestone(userId: string, kind: string) {
  const m = MILESTONES[kind];
  if (!m) return { sent: 0, reason: "unknown milestone" };
  const { data: p } = await supabase.from("profiles").select("name, locale, email_opt_out, store_slug").eq("id", userId).single();
  const lang: Lang = p?.locale === "en" ? "en" : "ar";
  const [title, line, perks] = m[lang];
  const storeUrl = p?.store_slug ? `https://qetaatak.com/store/${p.store_slug}` : `https://qetaatak.com/s/${userId}`;
  const isStore = kind === "store";
  const pushBody = `${line} ${lang === "ar" ? "مزاياك:" : "Your perks:"} ${perks[0]}`;
  // power_seller arrives as a message from قطعتك in the app (with its own push), so only the email is sent here.
  const pushed = kind === "power_seller" ? false : await sendPush(userId, title, pushBody, { type: "points" });
  let emailed = false;
  if (p?.email_opt_out !== true) {
    const { data: u } = await supabase.auth.admin.getUserById(userId);
    if (u.user?.email) {
      const html = `<p style="font-size:17px"><b>${esc(line)}</b></p>
        <p>${lang === "ar" ? "المزايا اللي بقت ليك:" : "What you get now:"}</p>
        <ul style="padding-inline-start:18px">${perks.map((x) => `<li>${esc(x)}</li>`).join("")}</ul>
        ${isStore ? (lang === "ar"
          ? `<p><b>🔗 لينك متجرك تبعته لأي حد:</b><br><a href="${storeUrl}" dir="ltr">${storeUrl}</a></p>
             <p>عايز اللينك باسمك؟ من التطبيق: حسابي ← متجري ← "عنوان المتجر" واكتب اسم بالإنجليزي (مثلاً ahmed-store) ← حفظ التغييرات.</p>`
          : `<p><b>🔗 Your store link to share:</b><br><a href="${storeUrl}">${storeUrl}</a></p>
             <p>Want a link with your name? In the app: Account → My store → "Store address", type a name in English (e.g. ahmed-store) → Save.</p>`) : ""}
        <p style="text-align:center;margin:22px 0"><a href="${isStore ? storeUrl : "https://qetaatak.com"}" style="background:#E8590C;color:#fff;text-decoration:none;padding:12px 22px;border-radius:12px;font-weight:800">${isStore ? (lang === "ar" ? "افتح متجرك" : "Open your store") : (lang === "ar" ? "افتح قطعتك" : "Open Qetaatak")}</a></p>`;
      emailed = await sendEmail({ email: u.user.email, name: p?.name ?? null, locale: lang }, title,
        layout(lang, hello(lang, p?.name ?? null), html));
    }
  }
  return { pushed, emailed };
}

// ---------------------------------------------------------------- storage cleanup

/** Removes files of deleted messages, ads and accounts (queued by database triggers), via the Storage API. */
async function mediaCleanup() {
  let removed = 0;
  for (let round = 0; round < 6; round++) {
    const { data, error } = await supabase.rpc("media_trash_take", { p_limit: 500 });
    if (error) throw error;
    const rows = (data ?? []) as { id: number; bucket: string; path: string }[];
    if (!rows.length) break;
    const byBucket = new Map<string, { id: number; path: string }[]>();
    for (const r of rows) byBucket.set(r.bucket, [...(byBucket.get(r.bucket) ?? []), r]);
    const done: number[] = [];
    for (const [bucket, items] of byBucket) {
      for (let i = 0; i < items.length; i += 100) {
        const part = items.slice(i, i + 100);
        const { error: e } = await supabase.storage.from(bucket).remove(part.map((x) => x.path));
        if (!e) { done.push(...part.map((x) => x.id)); removed += part.length; }
      }
    }
    if (!done.length) break;
    const { error: e2 } = await supabase.rpc("media_trash_done", { p_ids: done });
    if (e2) throw e2;
    if (rows.length < 500) break;
  }
  return { removed };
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
      case "media_cleanup":
        result = await mediaCleanup();
        break;
      case "new_message":
        result = await newMessage(Number(body.message_id));
        break;
      case "store_request":
        result = await storeRequest(Number(body.request_id));
        break;
      case "listing_removed":
        result = await listingRemoved(Number(body.listing_id));
        break;
      case "game_reminder": {
        const { data: n, error } = await supabase.from("notifications")
          .select("user_id,title,body,group_key,read_at").eq("id", Number(body.notification_id)).maybeSingle();
        if (error) throw error;
        result = { sent: 0 };
        if (n && !n.read_at && String(n.group_key).startsWith("door-game:")) {
          const { data: subscribed } = await supabase.from("game_reminders")
            .select("user_id").eq("user_id", n.user_id).maybeSingle();
          if (subscribed) result = { sent: await sendPush(n.user_id, n.title, n.body,
            { type: "open", screen: "games" }, false) };
        }
        break;
      }
      case "external_price_drop_push": {
        const { data: n, error } = await supabase.from("notifications")
          .select("user_id,title,body,data,group_key").eq("id", Number(body.notification_id)).maybeSingle();
        if (error) throw error;
        if (!n || !String(n.group_key).startsWith("external-price:")) {
          result = { sent: 0 };
          break;
        }
        result = { sent: await sendPush(n.user_id, n.title, n.body,
          { type: "open", screen: "priceWatch" }, false) };
        break;
      }
      case "price_drop":
        result = await priceDrop(Number(body.listing_id), Number(body.old_price));
        break;
      case "cleanup":
        result = await cleanupPhotos();
        break;
      case "daily_channel_post":
        result = await dailyChannelPost();
        break;
      case "milestone":
        result = await milestone(String(body.user_id), String(body.milestone));
        break;
      case "bump_request":
        result = await bumpRequest(Number(body.request_id));
        break;
      case "weekly_jobs_post":
        result = await weeklyJobsPost();
        break;
      case "weekly_deals_email":
        result = await weeklyDealsEmail(Number(body.limit ?? 280));
        break;
      case "partner_outreach":
        result = await partnerOutreach(Number(body.limit ?? 20));
        break;
      case "december_update_email":
        result = await decemberUpdateEmail(Number(body.limit ?? 280));
        break;
      case "update_announce":
        result = await updateAnnounce(body);
        break;
      case "broadcast":
        result = await broadcast(String(body.title ?? ""), String(body.body ?? ""),
          body.data as Record<string, unknown> | undefined, body.stored === true);
        break;
      case "invite_joined":
        result = await inviteJoined(String(body.user_id), String(body.name ?? ""));
        break;
      case "bid":
        result = await bidNotify(body);
        break;
      case "feature_announce":
        result = await featureAnnounce(body);
        break;
      case "call":
        result = await pushCall(body);
        break;
      case "call_missed":
        result = await callMissed(body);
        break;
      case "social":
        result = await socialNotify(body);
        break;
      case "job_application":
        result = await jobApplication(body);
        break;
      case "favorite_added":
        result = await favoriteAdded(Number(body.listing_id));
        break;
      case "review_needed":
        result = await reviewNeeded(Number(body.listing_id));
        break;
      case "listing_approved":
        result = await listingApproved(Number(body.listing_id));
        break;
      case "coupon_push":
        result = await couponPush();
        break;
      case "daily_push":
        result = await dailyPush();
        break;
      case "season_push": // one message to everybody (guests too), e.g. Happy New Year
        result = await pushBoth({
          id: 0, action: String(body.action ?? "home"),
          title_ar: String(body.title_ar ?? "قطعتك"), body_ar: String(body.body_ar ?? ""),
          title_en: body.title_en ? String(body.title_en) : null, body_en: body.body_en ? String(body.body_en) : null,
        }, "'news_{lang}' in topics");
        break;
      case "daily_tips":
        result = await dailyTips();
        break;
      case "weekly_report":
        result = await weeklyReport(body.stats ?? {});
        break;
      case "support":
        result = await supportToUser(Number(body.message_id));
        break;
      case "support_to_admin":
        result = await supportToAdmins(Number(body.message_id));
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
