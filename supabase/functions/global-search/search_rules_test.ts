import { cacheKey, categoryTitleMatches, coursePage, matchesSite, safeExternalUrl, uniqueLinks, youtubeVideo } from "./search_rules.ts";
const assert = (ok: boolean) => { if (!ok) throw new Error("assertion failed"); };
Deno.test("cache isolates section and browse mode", () => {
  assert(cacheKey("apple", 1, false) !== cacheKey("apple", 2, false));
  assert(cacheKey("apple", 1, false) !== cacheKey("apple", 1, true));
});
Deno.test("external URLs and direct YouTube video IDs", () => {
  assert(youtubeVideo("https://www.youtube.com/watch?v=dQw4w9WgXcQ"));
  assert(youtubeVideo("https://youtu.be/dQw4w9WgXcQ"));
  assert(!youtubeVideo("https://evil.example/?q=youtube.com/watch?v=dQw4w9WgXcQ"));
  assert(!youtubeVideo("https://youtube.com/results?search_query=physics"));
  assert(!safeExternalUrl("javascript:alert(1)"));
  assert(!safeExternalUrl("https://127.0.0.1/"));
  assert(!safeExternalUrl("https://youtube.com@evil.example/"));
  assert(!matchesSite("https://youtube.com.evil.example/watch", "youtube.com"));
  assert(!matchesSite("https://udemy.com/courses", "udemy.com/course"));
  assert(matchesSite("https://www.udemy.com/course/physics/", "udemy.com/course"));
});
Deno.test("dedupe URLs", () => assert(uniqueLinks([{product_url:"a"},{product_url:"a"},{product_url:"b"}]).length === 2));

Deno.test("specialised titles and direct course pages", () => {
  assert(categoryTitleMatches("Hotel & Catering Equipment", "معدات مطابخ المطاعم والفنادق"));
  assert(!categoryTitleMatches("Hotel & Catering Equipment", "مكتب للإيجار في قلب الشيخ زايد"));
  assert(!categoryTitleMatches("Commercial Solar Systems", "مولد كهرباء من بطارية السيارة"));
  assert(categoryTitleMatches("Commercial Solar Systems", "محطة طاقة شمسية"));
  assert(!coursePage("https://programs.edraak.org/en/learn/verify-certificate/example/"));
  assert(coursePage("https://www.coursera.org/learn/python"));
});
