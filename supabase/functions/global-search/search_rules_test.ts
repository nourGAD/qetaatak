import { extractPageImage, boatQuery, relevantWebTitle, cacheKey, categoryTitleMatches, coursePage, matchesSite, safeExternalUrl, uniqueLinks, youtubeVideo } from "./search_rules.ts";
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

import { approvedUrl, normalizeOffer, parseFeeds } from "./auto_deals.ts";
Deno.test("auto deals only accepts approved HTTPS merchant links", () => {
  assert(!!approvedUrl("https://www.noon.com/egypt-en/product", ["noon.com"]));
  assert(!approvedUrl("https://noon.com.evil.example/product", ["noon.com"]));
  assert(!approvedUrl("http://noon.com/product", ["noon.com"]));
  assert(!approvedUrl("https://noon.com@evil.example/product", ["noon.com"]));
});
Deno.test("auto deals excludes expired, non-discounted and malformed offers", () => {
  const feed = { id: "merchant", source: "Merchant", url: "https://example.com/feed", merchantDomains: ["example.com"] };
  const now = Date.parse("2026-12-13T00:00:00Z");
  const offer = {title: "Sample product", product_url: "https://example.com/product", price: 90, original_price: 100, currency:"EGP", expires_at:"2026-12-15T00:00:00Z"};
  assert(normalizeOffer(offer, feed, now)?.verified_until === "2026-12-14T00:00:00.000Z");
  assert(!normalizeOffer({...offer, expires_at:"2026-12-12T00:00:00Z"}, feed, now));
  assert(!normalizeOffer({...offer, original_price: 90}, feed, now));
  assert(!normalizeOffer({...offer, in_stock: false}, feed, now));
  assert(!normalizeOffer({...offer, price: "90"}, feed, now));
  assert(parseFeeds("[]").length === 0);
  assert(parseFeeds(JSON.stringify([feed, feed])).length === 1);
});

import { normalizeEgyptianSearch, allowFashionBrands, legitimateSoftwareTitle } from "./search_rules.ts";
Deno.test("Egyptian numerals, isolated brand sites and software provenance filter", () => {
  assert(normalizeEgyptianSearch("  آيفون ١٦  برو  ") === "آيفون 16 برو");
  assert(!allowFashionBrands("Mobiles & Electronics", true));
  assert(allowFashionBrands("Fashion", true));
  assert(allowFashionBrands("", false));
  assert(!legitimateSoftwareTitle("Windows crack keygen"));
  assert(!legitimateSoftwareTitle("برنامج مكرك"));
  assert(legitimateSoftwareTitle("Microsoft 365 subscription"));
});

import { awinRow, awinPage } from "./awin_coupons.ts";
Deno.test("Awin only imports joined, active and geographically eligible promo codes", () => {
  const now = Date.parse("2026-12-15T00:00:00Z");
  const sample = { promotionId: 1, type: "voucher", advertiser: { joined: true, name: "Store" },
    title: "15% off", startDate: "2026-12-01T00:00:00", endDate: "2026-12-31T00:00:00",
    urlTracking: "https://www.awin1.com/cread.php", regions: { all: false, list: [{ countryCode: "EG" }] },
    voucher: { code: "EXAMPLE" } };
  assert(awinRow(sample, now)?.code === "EXAMPLE");
  assert(awinRow(sample, now)?.region === "EG");
  assert(!awinRow({ ...sample, advertiser: { joined: false, name: "Store" } }, now));
  assert(!awinRow({ ...sample, endDate: "2026-12-14T00:00:00" }, now));
  assert(!awinRow({ ...sample, startDate: "2027-01-01T00:00:00" }, now));
  assert(!awinRow({ ...sample, voucher: { code: null } }, now));
  assert(!awinRow({ ...sample, urlTracking: "http://example.com" }, now));
  assert(!awinRow({ ...sample, regions: { all: false } }, now));
  assert(awinPage({ promotions: [sample] })?.length === 1);
  assert(awinPage({ unexpected: [sample] }) === null);
});

Deno.test("general marine search matches boats, not unrelated shopping results", () => {
  assert(boatQuery("مركب"));
  assert(boatQuery("boat for sale"));
  assert(!boatQuery("مركب كيميائي"));
  assert(relevantWebTitle("مركب", "مراكب للبيع في مصر"));
  assert(relevantWebTitle("مركب", "مركبات بحرية للبيع"));
  assert(!relevantWebTitle("مركب", "لعبة قارب للأطفال"));
  assert(!relevantWebTitle("مركب", "موبايل للبيع"));
  assert(relevantWebTitle("ايفون 15", "آيفون 15 للبيع"));
  assert(!relevantWebTitle("ايفون 15", "آيفون 14 للبيع"));
});

import { confirmedCouponRegion } from "./partner_coupons.ts";
Deno.test("unknown and conflicting coupon regions never become local", () => {
  assert(confirmedCouponRegion([], "Egypt sale") === null);
  assert(confirmedCouponRegion(["EG"], "Скидка 100 000 руб") === null);
  assert(confirmedCouponRegion(["EG", "SA"], "KSA offer") === "SA");
  assert(confirmedCouponRegion(["EG", "SA"], "Egypt sale") === "EG");
  assert(confirmedCouponRegion(["EG", "SA"], "Egypt and Saudi sale") === "EG,SA");
  assert(confirmedCouponRegion(["EG", "SA"], "Sale") === "EG,SA");
  assert(confirmedCouponRegion(["EG"], "Shop with us") === "EG");
  assert(confirmedCouponRegion(["WW"], "Sale") === null);
});

Deno.test("page image extraction: og, twitter, JSON-LD, relative", () => {
  assert(extractPageImage('<meta property="og:image" content="https://cdn.example.com/a.jpg">', "https://shop.example.com/p/1") === "https://cdn.example.com/a.jpg");
  assert(extractPageImage('<meta content="//cdn.example.com/b.png" name="twitter:image">', "https://shop.example.com/p/1") === "https://cdn.example.com/b.png");
  assert(extractPageImage('<script type="application/ld+json">{"@type":"Product","image":["https://cdn.example.com/c.webp"]}</script>', "https://shop.example.com/p/1") === "https://cdn.example.com/c.webp");
  assert(extractPageImage('<script type="application/ld+json">{"image":{"@type":"ImageObject","url":"/img/d.jpg"}}</script>', "https://shop.example.com/p/1") === "https://shop.example.com/img/d.jpg");
  assert(extractPageImage("<p>no photo</p>", "https://shop.example.com/p/1") === null);
  assert(extractPageImage('<meta property="og:image" content="javascript:alert(1)">', "https://shop.example.com/p/1") === null);
});
