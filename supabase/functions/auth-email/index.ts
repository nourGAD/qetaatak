// Supabase Auth "Send Email" hook: every login email (sign-up code, password reset code, email change…)
// goes out through Brevo from the qetaatak.com domain, in Arabic + English, and each send is logged
// (public.app_status "auth_email") so the admin sees failures. Configured by .github/workflows/auth-email-hook.yml.
import { reportStatus } from "../_shared/status.ts";

const BREVO_API_KEY = Deno.env.get("BREVO_API_KEY") ?? "";
const HOOK_SECRET = (Deno.env.get("AUTH_HOOK_SECRET") ?? "").replace(/^v1,whsec_/, "");
const FROM_NAME = "قطعتك Qetaatak";
// Tried in order: the domain addresses first; the old address only as a last resort.
const SENDERS = [Deno.env.get("AUTH_SENDER_EMAIL") ?? "no-reply@qetaatak.com", "partners@qetaatak.com", Deno.env.get("SENDER_EMAIL") ?? ""]
  .filter((s, i, a) => s && a.indexOf(s) === i);
const REPLY_TO = "partners@qetaatak.com";

type Kind = "signup" | "recovery" | "email_change" | "magiclink" | "invite" | "reauthentication" | string;

const TEXT: Record<string, { subject: string; ar: string; en: string }> = {
  signup: { subject: "كود تأكيد حسابك – قطعتك | Confirm your account", ar: "أهلاً بيك في قطعتك! اكتب الكود ده في التطبيق عشان تأكّد حسابك:", en: "Welcome to Qetaatak! Enter this code in the app to confirm your account." },
  recovery: { subject: "كود تغيير كلمة السر – قطعتك | Password reset code", ar: "اكتب الكود ده في التطبيق عشان تغيّر كلمة السر:", en: "Enter this code in the app to reset your password." },
  email_change: { subject: "كود تأكيد الإيميل الجديد – قطعتك | Confirm your new email", ar: "اكتب الكود ده في التطبيق عشان تأكّد الإيميل الجديد:", en: "Enter this code in the app to confirm your new email." },
  magiclink: { subject: "كود الدخول – قطعتك | Your login code", ar: "اكتب الكود ده في التطبيق عشان تدخل:", en: "Enter this code in the app to log in." },
  invite: { subject: "دعوة لقطعتك | You're invited to Qetaatak", ar: "اتعزمت على قطعتك. اكتب الكود ده في التطبيق:", en: "You've been invited to Qetaatak. Enter this code in the app." },
  reauthentication: { subject: "كود التأكيد – قطعتك | Confirmation code", ar: "اكتب الكود ده في التطبيق للتأكيد:", en: "Enter this code in the app to confirm." },
};

function html(kind: Kind, token: string): string {
  const t = TEXT[kind] ?? TEXT.reauthentication;
  const code = token.replace(/[^0-9A-Za-z]/g, "");
  return `<!DOCTYPE html><html dir="rtl" lang="ar"><body style="margin:0;background:#f6f5f2">
<div dir="rtl" style="font-family:Tahoma,Arial,sans-serif;max-width:480px;margin:auto;padding:24px;color:#1b1f24;background:#fff">
  <h2 style="color:#e8590c;margin:0 0 8px">قطعتك · Qetaatak</h2>
  <p style="font-size:16px">${t.ar}</p>
  <p style="font-size:32px;font-weight:bold;letter-spacing:8px;background:#fff4ec;border-radius:10px;padding:14px;text-align:center;direction:ltr">${code}</p>
  <p style="color:#888;font-size:13px">الكود صالح ٣٠ دقيقة. لو إنت مش اللي طلبت ده، تجاهل الإيميل.</p>
  <hr style="border:none;border-top:1px solid #eee">
  <p dir="ltr" style="color:#555;font-size:13px">${t.en} The code is valid for 30 minutes. If you didn't request it, ignore this email.</p>
</div></body></html>`;
}

async function send(to: string, kind: Kind, token: string): Promise<{ ok: boolean; detail: string }> {
  const t = TEXT[kind] ?? TEXT.reauthentication;
  let last = "";
  for (const from of SENDERS) {
    const res = await fetch("https://api.brevo.com/v3/smtp/email", {
      method: "POST",
      headers: { "api-key": BREVO_API_KEY, "content-type": "application/json", accept: "application/json" },
      body: JSON.stringify({
        sender: { email: from, name: FROM_NAME },
        replyTo: { email: REPLY_TO, name: FROM_NAME },
        to: [{ email: to }],
        subject: t.subject,
        htmlContent: html(kind, token),
        tags: ["auth", String(kind)],
      }),
      signal: AbortSignal.timeout(10000),
    }).catch((e) => ({ ok: false, status: 0, text: async () => String(e) }) as unknown as Response);
    if (res.ok) return { ok: true, detail: `${kind} from ${from}` };
    last = `${from}: ${res.status} ${(await res.text()).slice(0, 160)}`;
    console.error("brevo", last);
  }
  return { ok: false, detail: last };
}

/** Standard Webhooks signature check (what Supabase Auth hooks use): HMAC-SHA256 of "id.timestamp.body". */
async function verified(req: Request, body: string): Promise<boolean> {
  const id = req.headers.get("webhook-id") ?? "";
  const ts = req.headers.get("webhook-timestamp") ?? "";
  const sigs = (req.headers.get("webhook-signature") ?? "").split(" ").map((s) => s.split(",")[1]).filter(Boolean);
  if (!HOOK_SECRET || !id || !ts || !sigs.length) return false;
  if (Math.abs(Date.now() / 1000 - Number(ts)) > 300) return false;
  const key = await crypto.subtle.importKey("raw", Uint8Array.from(atob(HOOK_SECRET), (c) => c.charCodeAt(0)),
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${id}.${ts}.${body}`)));
  const expected = btoa(String.fromCharCode(...mac));
  return sigs.includes(expected);
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("ok");
  const body = await req.text();
  let data: { user?: { email?: string; new_email?: string }; email_data?: { token?: string; token_new?: string; email_action_type?: string } };
  try {
    if (!(await verified(req, body))) throw new Error("signature");
    data = JSON.parse(body);
  } catch (e) {
    console.error("bad request", String(e));
    return new Response(JSON.stringify({ error: { http_code: 401, message: "bad signature" } }), { status: 401, headers: { "content-type": "application/json" } });
  }
  const kind = data.email_data?.email_action_type ?? "signup";
  const email = data.user?.email ?? "";
  const token = data.email_data?.token ?? "";
  let r = await send(email, kind, token);
  // Email change with "secure" mode: a second code goes to the new address.
  if (r.ok && kind === "email_change" && data.user?.new_email && data.email_data?.token_new) {
    r = await send(data.user.new_email, kind, data.email_data.token_new);
  }
  await reportStatus("auth_email", r.ok, r.detail);
  if (!r.ok) {
    return new Response(JSON.stringify({ error: { http_code: 500, message: "Couldn't send the email, try again" } }), { status: 500, headers: { "content-type": "application/json" } });
  }
  return new Response("{}", { headers: { "content-type": "application/json" } });
});
