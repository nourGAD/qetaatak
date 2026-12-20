import { assertEquals } from "jsr:@std/assert@1";
import { parseRss } from "./news.ts";

Deno.test("parseRss keeps title, source and link", () => {
  const xml = `<rss><channel><item><title>الأهلي يفوز - يلا كورة</title><link>https://news.google.com/rss/articles/abc</link>
  <pubDate>Sun, 20 Dec 2026 08:00:00 GMT</pubDate><source url="https://www.yallakora.com">يلا كورة</source></item>
  <item><title>bad</title><link>javascript:alert(1)</link></item></channel></rss>`;
  const r = parseRss(xml);
  assertEquals(r.length, 1);
  assertEquals(r[0].title, "الأهلي يفوز");
  assertEquals(r[0].source, "يلا كورة");
  assertEquals(r[0].published_at, "2026-12-20T08:00:00.000Z");
});
