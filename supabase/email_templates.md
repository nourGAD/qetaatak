# Supabase auth email templates (code instead of link)

The app asks for a **code** (no links), so the emails must contain `{{ .Token }}`.
Paste each template in: **Supabase → Authentication → Emails → Templates**.

---

## Reset Password

**Subject:** `كود تغيير كلمة السر – قطعتك | Password reset code`

```html
<div dir="rtl" style="font-family:Tahoma,Arial,sans-serif;max-width:480px;margin:auto;padding:24px;color:#1b1f24">
  <h2 style="color:#e8590c;margin:0 0 8px">قطعتك · Qetaatak</h2>
  <p>اكتب الكود ده في التطبيق عشان تغيّر كلمة السر:</p>
  <p style="font-size:32px;font-weight:bold;letter-spacing:8px;background:#fff4ec;border-radius:10px;padding:14px;text-align:center;direction:ltr">{{ .Token }}</p>
  <p style="color:#888;font-size:13px">لو إنت مش اللي طلبت ده، تجاهل الإيميل.</p>
  <hr style="border:none;border-top:1px solid #eee">
  <p dir="ltr" style="color:#555;font-size:13px">Enter this code in the app to reset your password. If you didn't request it, ignore this email.</p>
</div>
```

---

## Confirm signup

**Subject:** `كود تأكيد حسابك – قطعتك | Confirm your account`

```html
<div dir="rtl" style="font-family:Tahoma,Arial,sans-serif;max-width:480px;margin:auto;padding:24px;color:#1b1f24">
  <h2 style="color:#e8590c;margin:0 0 8px">قطعتك · Qetaatak</h2>
  <p>أهلاً بيك! اكتب الكود ده في التطبيق عشان تأكّد حسابك:</p>
  <p style="font-size:32px;font-weight:bold;letter-spacing:8px;background:#fff4ec;border-radius:10px;padding:14px;text-align:center;direction:ltr">{{ .Token }}</p>
  <hr style="border:none;border-top:1px solid #eee">
  <p dir="ltr" style="color:#555;font-size:13px">Welcome! Enter this code in the app to confirm your account.</p>
</div>
```

---

## Send auth emails through Brevo (recommended)

Supabase's built-in email sender only allows a few emails per hour, which is enough for testing only.
**Authentication → Emails → SMTP Settings → Enable custom SMTP**:

| Field | Value |
|---|---|
| Sender email | the email verified in Brevo |
| Sender name | `قطعتك Qetaatak` |
| Host | `smtp-relay.brevo.com` |
| Port | `587` |
| Username | your Brevo SMTP login (Brevo → SMTP & API → **SMTP** tab) |
| Password | a Brevo **SMTP key** (`xsmtpsib-...`, same tab) |

Then under **Authentication → Rate Limits** you can raise "emails per hour".
