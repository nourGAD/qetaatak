import { deliverCouponPush } from "./coupon_push.ts";

function check(ok: boolean) { if (!ok) throw new Error("assertion failed"); }

Deno.test("empty queue does not notify", async () => {
  const result = await deliverCouponPush("ar", async () => [], async () => { throw Error("unexpected finish"); }, async () => { throw Error("unexpected send"); });
  check(result.count === 0 && !result.sent);
});

Deno.test("new coupons are batched and open deals in both languages", async () => {
  for (const lang of ["ar", "en"] as const) {
    let finished = false;
    const result = await deliverCouponPush(lang, async () => [1, 2], async (l, ids, sent) => {
      finished = l === lang && ids.length === 2 && sent;
    }, async (condition, title, body, data) => {
      check(condition === `'coupons_${lang}' in topics` && title.length > 0 && body.length > 0 && data.screen === "deals" && data.type === "open");
      return true;
    });
    check(finished && result.count === 2 && result.sent);
  }
});

Deno.test("failed or thrown sends release queue for retry", async () => {
  for (const throws of [false, true]) {
    let released = false;
    try {
      await deliverCouponPush("en", async () => [1], async (_, ids, sent) => {
        released = !sent && ids[0] === 1;
      }, async () => { if (throws) throw Error("network"); return false; });
    } catch (_) { check(throws); }
    check(released);
  }
});
