export type CouponLang = "ar" | "en";
type Send = (condition: string, title: string, body: string, data: Record<string, string>) => Promise<boolean>;

// Keep in sync with the couponPushMessageTitle/Body translation keys.
const copy = {
  ar: ["كوبونات جديدة على قطعتك", "افتح العروض وشوف الأكواد المتاحة لبلدك."],
  en: ["New coupons on Qetaatak", "Open offers to see the codes available for your country."],
};

export async function deliverCouponPush(
  lang: CouponLang,
  claim: (lang: CouponLang) => Promise<number[]>,
  finish: (lang: CouponLang, ids: number[], sent: boolean) => Promise<void>,
  send: Send,
): Promise<{ count: number; sent: boolean }> {
  const ids = await claim(lang);
  if (!ids.length) return { count: 0, sent: false };
  const [title, body] = copy[lang];
  let sent = false;
  try {
    sent = await send(`'coupons_${lang}' in topics`, title, body, {
      type: "open", screen: "deals",
    });
  } finally {
    await finish(lang, ids, sent);
  }
  return { count: ids.length, sent };
}
