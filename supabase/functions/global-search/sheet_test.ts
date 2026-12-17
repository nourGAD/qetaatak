import { assertEquals } from "jsr:@std/assert@1";
import { offerLink, offers } from "./sheet.ts";

const header = "Date|Product Name|Category|Sale Price|Original Price|Discount|Affiliate URL|Product URL|Offer Type|Country|Image URL|Expiry Date|Store".split("|");
const row = (affiliate: string, product: string, store: string) =>
  ["2026-12-16", "Fresh electric kettle 1.7L", "Kitchen", "869.00", "1,500.00", "42%", affiliate, product,
    "Daily Deal", "EG", "", "2026-12-20", store];

Deno.test("Jumia affiliate links are kept (they carry our commission)", () => {
  assertEquals(offerLink("https://jmia.io/jGdklz5", "https://www.jumia.com.eg/ar/fresh-kettle-22596338.html", ""),
    "https://jmia.io/jGdklz5");
});

Deno.test("a JUMIA_DEEPLINK template wraps the product page", () => {
  assertEquals(offerLink("https://jmia.io/x", "https://www.jumia.com.eg/a.html", "https://t.example/?u={url}"),
    "https://t.example/?u=https%3A%2F%2Fwww.jumia.com.eg%2Fa.html");
});

Deno.test("other affiliate links are kept", () => {
  assertEquals(offerLink("https://onelink.shein.com/abc", "https://ar.shein.com/item.html"), "https://onelink.shein.com/abc");
});

Deno.test("sheet rows use the working link", () => {
  const now = Date.parse("2026-12-17T12:00:00Z");
  const { result } = offers([header,
    row("https://jmia.io/jGdklz5", "https://www.jumia.com.eg/ar/fresh-kettle-22596338.html", "Jumia"),
    row("https://onelink.shein.com/abc", "https://ar.shein.com/kettle.html", "SHEIN")], now);
  assertEquals(result.map(r => r.product_url),
    ["https://jmia.io/jGdklz5", "https://onelink.shein.com/abc"]);
});
