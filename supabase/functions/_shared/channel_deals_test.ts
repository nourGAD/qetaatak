import {
  channelCouponAllowed, channelCouponBlocks, allChannelCoupons, channelRegion,
  channelCouponUrl, splitChannelBlocks, type ChannelCoupon,
} from "./channel_deals.ts";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";

function assert(value: unknown, msg = "assertion failed") {
  if (!value) throw new Error(msg);
}
const sample: ChannelCoupon = {
  id: 1, store: "Store", title: "خصم 10%\n10% off", code: "CODE1",
  url: "https://example.com/deal?ref=q", region: "EG", source: "manual",
  created_at: "2026-12-16T00:00:00Z",
};
Deno.test("all active country pages are read, even beyond default page size", async () => {
  const rows = Array.from({ length: 425 }, (_, i) => ({
    ...sample, id: i + 1, code: "CODE" + i,
    region: ["EG", "AE", "SA", "US", "GB", "DE", null][i % 7],
  }));
  rows.push({ ...sample, id: 426, store: "Florose", code: "FL54", source: "dcm" });
  let queries = 0;
  const db = {
    from(table: string) {
      assert(table === "coupons");
      let last = 0;
      return {
        select() { return this; },
        eq(k: string, v: boolean) { assert(k === "active" && v); return this; },
        or(filter: string) { assert(filter.includes("expires_at.gt.")); return this; },
        order(field: string) { assert(field === "id"); return this; },
        limit(n: number) { assert(n === 200); return this; },
        gt(_k: string, v: number) { last = v; return this; },
        then(resolve: (data: unknown) => void) {
          queries++;
          resolve({data: rows.filter((c) => c.id > last).slice(0, 200), error: null});
        },
      };
    },
  } as unknown as SupabaseClient;
  const all = await allChannelCoupons(db);
  assert(all.length === 425 && queries === 4);
  assert(all[0].id === 425);
  const blocks = channelCouponBlocks(all);
  assert(blocks.length === 425);
  const messages = splitChannelBlocks(blocks);
  assert(messages.length > 1);
  assert(messages.every((m) => m.length <= 3800));
  assert(blocks.every((b) => messages.some((m) => m.includes(b))));
  assert(!messages.join("\n").includes("FL54"));
});
Deno.test("country labels, links, source restrictions and duplicates", () => {
  assert(channelRegion(null) === "🌍");
  assert(channelRegion("SA,AE,SA", "en").includes("Saudi Arabia"));
  assert(channelRegion("SA,AE,SA", "en").includes("United Arab Emirates"));
  assert(channelCouponUrl(sample.url) === sample.url);
  assert(channelCouponUrl("javascript:alert(1)") === "https://qetaatak.com");
  assert(!channelCouponAllowed({ ...sample, store: "Florose", code: "fl54" }));
  assert(!channelCouponAllowed({ ...sample, source: "DCM Network" }));
  const blocks = channelCouponBlocks([sample, sample], "en");
  assert(blocks.length === 1);
  assert(blocks[0].includes("10% off") && blocks[0].includes("code: CODE1"));
  assert(blocks[0].includes(sample.url!));
});
Deno.test("oversized entries are not truncated or split inside emoji", () => {
  const long = "🔥".repeat(3000);
  const chunks = splitChannelBlocks([long]);
  assert(chunks.every((c) => c.length <= 3800));
  assert(chunks.join("") === long);
});

import { shortlist } from "./channel_deals.ts";
import { csv, offers } from "../global-search/sheet.ts";
Deno.test("three EG codes then Saudi and another country, no duplicate codes",()=>{
  const rows=["EG","EG","EG","EG","SA","AE"].map((region,i)=>({...sample,region,code:"C"+i,title:i+"%"}));
  const selected=shortlist([...rows,rows[4]]);
  assert(selected.map(c=>c.code).join()==="C3,C2,C1,C4,C5");
  assert(channelRegion("EG").includes("🇪🇬"));
});
Deno.test("sheet opens Jumia product pages, deduplicates and expires at Cairo time",()=>{
 const rows=csv('Date,Product Name,Category,Sale Price,Original Price,Discount,Affiliate URL,Product URL,Offer Type,Country,Image URL,Expiry Date,Store\n2026-12-16,"TV, 55","TV","1,100",2000,45%,https://jmia.io/test,https://www.jumia.com.eg/item,Flash Sale,EG,,2026-12-17 11:00,Jumia');
 const out=offers([...rows,rows[1]],Date.parse("2026-12-17T08:59Z"));
 assert(out.result[0].flash_sale && out.result.length===1 && out.result[0].product_url==="https://www.jumia.com.eg/item");
 assert(offers(rows,Date.parse("2026-12-17T09:00Z")).result.length===0);
});
