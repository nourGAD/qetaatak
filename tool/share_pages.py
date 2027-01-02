#!/usr/bin/env python3
"""Writes build/web/l/<id>.html for every live ad and build/web/c/<id>.html for every section: a copy of the
app page with its own title, description and photo in the link-preview tags (WhatsApp/Facebook) and as plain
text Google can read, plus sitemap.xml and robots.txt for Google.
(firebase.json has cleanUrls, so /l/<id> serves l/<id>.html; other ids fall back to the app.)"""
import html, json, os, re, sys, urllib.request

WEB = sys.argv[1] if len(sys.argv) > 1 else "build/web"
URL = os.environ.get("SUPABASE_URL", "https://bzwowgnodhctdygdbrip.supabase.co")
KEY = os.environ.get("SUPABASE_KEY", "sb_publishable_5LjZ39HVVf6Ovwd50PIkEg_2vZRV5Vt")
SITE = "https://qetaatak.com"

req = urllib.request.Request(
    f"{URL}/rest/v1/listings?select=id,seller_id,title,price,description,category_id,listing_images(url,sort_order)"
    "&status=in.(active,reserved)&order=id.desc&limit=3000",
    headers={"apikey": KEY, "Authorization": f"Bearer {KEY}"})
ads = json.load(urllib.request.urlopen(req, timeout=60))
page = open(os.path.join(WEB, "index.html"), encoding="utf-8").read()

def link_list(title, items):
    """A plain list of links (Arabic names) so Google can find and read the pages."""
    if not items:
        return ""
    lis = "".join(f'<li><a href="{html.escape(u, quote=True)}">{html.escape(t)}</a></li>' for u, t in items)
    return f'<h2 style="font-size:15px">{html.escape(title)}</h2><ul>{lis}</ul>'

def meta(prop, value):
    return f'<meta property="{prop}" content="{html.escape(value, quote=True)}">'


def seo_page(title, desc, image, url, kind, heading, body_text, more_html=""):
    """The app page with this item's tags, a canonical link and readable text while the app loads."""
    tags = "\n".join([
        meta("og:title", title), meta("og:description", desc), meta("og:image", image),
        meta("og:url", url), meta("og:type", kind),
        f'<meta name="description" content="{html.escape(desc, quote=True)}">',
        f'<link rel="canonical" href="{html.escape(url, quote=True)}">',
    ])
    out = re.sub(r'\s*<meta property="og:(title|description|image|type|url)"[^>]*>', "", page)
    out = re.sub(r'\s*<meta name="description"[^>]*>', "", out)
    out = re.sub(r"<title>[^<]*</title>", f"<title>{html.escape(title)}</title>", out, count=1)
    out = out.replace("</head>", tags + "\n</head>", 1)
    text = (f'<div id="seo" style="max-width:520px;margin:18px auto 0;padding:0 18px;text-align:center;color:#444">'
            f'<h1 style="font-size:18px;margin:0 0 6px">{html.escape(heading)}</h1>'
            f'<p style="font-size:14px;margin:0">{html.escape(body_text)}</p></div>')
    # Inside the loading screen (removed when the app has drawn), and for crawlers without JavaScript.
    out = out.replace('<div style="margin-top:8px;font-size:14px;color:#777">', text + '<div style="margin-top:8px;font-size:14px;color:#777">', 1)
    out = out.replace("</body>", f"<noscript>{text}{more_html}</noscript>\n</body>", 1)
    return out

os.makedirs(os.path.join(WEB, "l"), exist_ok=True)
for ad in ads:
    imgs = sorted(ad.get("listing_images") or [], key=lambda i: i.get("sort_order") or 0)
    price = ad.get("price") or 0
    title = ad["title"].strip()
    about = re.sub(r"\s+", " ", (ad.get("description") or "")).strip()
    desc = (f"{price:,.0f} ج.م · " if price > 0 else "") + about[:150]
    out = seo_page(f"{title} | قطعتك", desc or "إعلان على قطعتك", imgs[0]["url"] if imgs else f"{SITE}/og.png",
                   f"{SITE}/l/{ad['id']}", "product", title, desc or about[:300])
    with open(os.path.join(WEB, "l", f"{ad['id']}.html"), "w", encoding="utf-8") as f:
        f.write(out)
print(f"share pages: {len(ads)}")

# Sections: /c/<id> pages with the section's name.
req = urllib.request.Request(f"{URL}/rest/v1/categories?select=id,name_ar,name_en,parent_id&order=id",
                             headers={"apikey": KEY, "Authorization": f"Bearer {KEY}"})
cats = json.load(urllib.request.urlopen(req, timeout=60))
os.makedirs(os.path.join(WEB, "c"), exist_ok=True)
children = {}
for c in cats:
    children.setdefault(c.get("parent_id"), []).append(c["id"])
def subtree(cid):
    out, todo = set(), [cid]
    while todo:
        x = todo.pop()
        if x in out:
            continue
        out.add(x)
        todo += children.get(x, [])
    return out
for c in cats:
    name = c["name_ar"]
    ids = subtree(c["id"])
    in_section = [(f"{SITE}/l/{a['id']}", a["title"].strip()) for a in ads if a.get("category_id") in ids][:40]
    subs = [(f"{SITE}/c/{x['id']}", x["name_ar"]) for x in cats if x.get("parent_id") == c["id"]]
    desc = f"إعلانات {name} في مصر على قطعتك: بيع واشتري واطلب ببلاش، وقارن أسعار المتاجر. ({c['name_en']})"
    out = seo_page(f"{name} في مصر | قطعتك", desc, f"{SITE}/og.png", f"{SITE}/c/{c['id']}", "website", name, desc,
                   link_list("أقسام " + name, subs) + link_list("أحدث إعلانات " + name, in_section))
    with open(os.path.join(WEB, "c", f"{c['id']}.html"), "w", encoding="utf-8") as f:
        f.write(out)
print(f"section pages: {len(cats)}")

# Stores: /store/<slug> pages with the store's name, logo and ads, so a store link looks right on
# WhatsApp, Facebook and Instagram.
store_urls = []
try:
    req = urllib.request.Request(
        f"{URL}/rest/v1/profiles?select=id,store_name,store_bio,avatar_url,store_slug,store_until,city"
        "&is_store=eq.true&store_slug=not.is.null&limit=1000",
        headers={"apikey": KEY, "Authorization": f"Bearer {KEY}"})
    stores = json.load(urllib.request.urlopen(req, timeout=60))
except Exception as e:
    print(f"store pages skipped: {e}")
    stores = []
os.makedirs(os.path.join(WEB, "store"), exist_ok=True)
import datetime as _dt
now_iso = _dt.datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%S")
for st in stores:
    slug = (st.get("store_slug") or "").strip()
    if not re.fullmatch(r"[a-z0-9-]{3,40}", slug):
        continue
    if st.get("store_until") and st["store_until"][:19] < now_iso:
        continue
    name = (st.get("store_name") or "متجر").strip()
    mine = [a for a in ads if a.get("seller_id") == st["id"]]
    first_img = next((sorted(a.get("listing_images") or [], key=lambda i: i.get("sort_order") or 0)[0]["url"]
                      for a in mine if a.get("listing_images")), None)
    bio = re.sub(r"\s+", " ", (st.get("store_bio") or "")).strip()
    desc = (bio[:150] + " · " if bio else "") + f"{len(mine)} إعلان على قطعتك" + (f" · {st['city']}" if st.get("city") else "")
    url = f"{SITE}/store/{slug}"
    out = seo_page(f"{name} | متجر على قطعتك", desc, st.get("avatar_url") or first_img or f"{SITE}/og.png",
                   url, "profile", f"🏪 {name}", desc,
                   link_list("إعلانات " + name, [(f"{SITE}/l/{a['id']}", a["title"].strip()) for a in mine[:60]]))
    with open(os.path.join(WEB, "store", f"{slug}.html"), "w", encoding="utf-8") as f:
        f.write(out)
    store_urls.append(url)
print(f"store pages: {len(store_urls)}")

# Community posts: /p/<id> pages so a shared post shows its text and photo on WhatsApp / Facebook.
post_urls = []
try:
    req = urllib.request.Request(
        f"{URL}/rest/v1/posts?select=id,section,body,images,link_url,as_brand,author:profiles!posts_user_id_fkey(name)"
        "&status=eq.active&order=created_at.desc&limit=2000",
        headers={"apikey": KEY, "Authorization": f"Bearer {KEY}"})
    posts = json.load(urllib.request.urlopen(req, timeout=60))
except Exception as e:
    print(f"post pages skipped: {e}")
    posts = []
os.makedirs(os.path.join(WEB, "p"), exist_ok=True)
SECTION_AR = {"health": "صحة وطب", "fitness": "رياضة ولياقة", "cars": "عربيات", "food": "أكل وطبخ", "tech": "تقنية وموبايلات",
              "home": "بيت وديكور", "pets": "حيوانات أليفة", "work": "شغل ونصايح", "travel": "سفر وخروجات", "general": "دردشة عامة"}
for po in posts:
    who = "قطعتك" if po.get("as_brand") else ((po.get("author") or {}).get("name") or "مستخدم")
    body = re.sub(r"\s+", " ", po.get("body") or "").strip()
    sec = SECTION_AR.get(po.get("section"), "")
    title = f"{who} على مجتمع قطعتك" + (f" · {sec}" if sec else "")
    desc = body[:180] or "بوست على مجتمع قطعتك"
    img = (po.get("images") or [None])[0]
    yt = re.search(r"(?:youtu\.be/|youtube\.com/(?:watch\?v=|shorts/|embed/|live/))([\w-]{11})", po.get("link_url") or "")
    if not img and yt:
        img = f"https://img.youtube.com/vi/{yt.group(1)}/hqdefault.jpg"
    url = f"{SITE}/p/{po['id']}"
    out = seo_page(title, desc, img or f"{SITE}/og.png", url, "article", f"🗣️ {who}", body[:1500], "")
    with open(os.path.join(WEB, "p", f"{po['id']}.html"), "w", encoding="utf-8") as f:
        f.write(out)
    post_urls.append(url)
print(f"post pages: {len(post_urls)}")

# Sitemap + robots for Google.

# ---------------- Price comparison pages: /p/<id> ----------------
# One page per product people searched for, listing every store's price (from our own searches),
# so Google can send "سعر … في مصر" searches here. Standalone HTML, readable without the app.
import hashlib, datetime, urllib.parse

def rest(path):
    r = urllib.request.Request(f"{URL}/rest/v1/{path}", headers={"apikey": KEY, "Authorization": f"Bearer {KEY}"})
    return json.load(urllib.request.urlopen(r, timeout=90))

base_cols = "query,title,price,currency,source,product_url,image_url,updated_at,provider"
since = (datetime.datetime.utcnow() - datetime.timedelta(days=45)).strftime("%Y-%m-%dT%H:%M:%S")
filt = (f"&price=gt.0&currency=eq.EGP&query=not.is.null&updated_at=gte.{since}"
        "&order=updated_at.desc&limit=8000")
try:
    rows = rest(f"external_products?select={base_cols},low_30,high_30,tracked_since{filt}")
except Exception:
    rows = rest(f"external_products?select={base_cols}{filt}")

SKIP = ("deals:", "lessons:", "jobs:", "abroad:", "under:", "outings:", "travel:")
groups = {}
for r in rows:
    q = (r.get("query") or "").strip()
    if len(q) < 3 or q.startswith(SKIP) or ":" in q or (r.get("provider") or "").startswith("auto-deals"):
        continue
    groups.setdefault(q, []).append(r)

def fmt(n):
    return f"{float(n):,.0f}"

compare = []
for q, items in groups.items():
    seen, offers = set(), []
    for it in sorted(items, key=lambda x: float(x["price"])):
        k = (it["source"], it["product_url"])
        if k in seen:
            continue
        seen.add(k); offers.append(it)
    if len(offers) >= 3 and len({o["source"] for o in offers}) >= 2:
        compare.append((q, offers[:30]))
compare.sort(key=lambda x: -len(x[1]))
compare = compare[:400]

PAGE = """<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title><meta name="description" content="{desc}"><link rel="canonical" href="{url}">
<meta property="og:title" content="{title}"><meta property="og:description" content="{desc}">
<meta property="og:image" content="{image}"><meta property="og:url" content="{url}"><meta property="og:type" content="website">
<link rel="icon" href="/favicon.png"><script type="application/ld+json">{ld}</script>
<style>
body{{margin:0;font-family:system-ui,-apple-system,"Segoe UI",Tahoma,sans-serif;background:#f6f5f2;color:#1d2433}}
header{{background:#13213a;color:#fff;padding:14px 18px;display:flex;align-items:center;gap:10px}}
header a{{color:#fff;text-decoration:none;font-weight:800;font-size:20px}} header img{{width:36px;height:36px;border-radius:9px}}
main{{max-width:880px;margin:0 auto;padding:18px}} h1{{font-size:22px;margin:6px 0}}
.sum{{background:#fff;border-radius:14px;padding:14px 16px;margin:12px 0;box-shadow:0 1px 3px #0001}}
.low{{color:#168a62;font-weight:800;font-size:20px}} .muted{{color:#667;font-size:13px}}
.o{{display:flex;gap:12px;align-items:center;background:#fff;border-radius:14px;padding:10px 12px;margin:8px 0;box-shadow:0 1px 3px #0001;text-decoration:none;color:inherit}}
.o img{{width:64px;height:64px;object-fit:contain;background:#fff;border-radius:8px;flex:none}}
.o .t{{flex:1;font-size:14px;line-height:1.4}} .o .p{{font-weight:800;color:#e8590c;white-space:nowrap}}
.o .s{{font-size:12px;color:#456;font-weight:600}} .best{{border:2px solid #168a62}}
.tag{{display:inline-block;background:#e6f4ee;color:#168a62;border-radius:8px;padding:1px 8px;font-size:12px;font-weight:700}}
.cta{{display:block;text-align:center;background:#e8590c;color:#fff;border-radius:12px;padding:13px;font-weight:800;text-decoration:none;margin:16px 0}}
ul{{padding-inline-start:18px}} li{{margin:4px 0}} a{{color:#1f5fbf}}
</style></head><body>
<header><img src="/icons/Icon-192.png" alt=""><a href="/">قطعتك</a></header>
<main>
<h1>{h1}</h1>
<div class="sum"><div>أقل سعر دلوقتي: <span class="low">{low} ج.م</span> في {low_store}</div>
<div class="muted">{count} عرض من {stores} متجر · الأسعار من {low} لحد {high} ج.م · آخر تحديث {updated}</div></div>
{offers}
<a class="cta" href="{app}">قارن الأسعار مباشرة على قطعتك ونبّهني لما السعر ينزل</a>
<p class="muted">الأسعار والتوفر من مواقع المتاجر وقت آخر تحديث وممكن تتغير؛ تأكد من السعر النهائي على موقع المتجر.
بعض الروابط ممكن تكسبنا عمولة من غير تكلفة إضافية عليك.</p>
{related}
</main></body></html>"""

os.makedirs(os.path.join(WEB, "p"), exist_ok=True)
compare_links = []
for q, offers in compare:
    pid = hashlib.sha1(q.encode("utf-8")).hexdigest()[:10]
    url = f"{SITE}/p/{pid}"
    low, high = offers[0], offers[-1]
    stores = sorted({o["source"] for o in offers})
    upd = max(o["updated_at"] for o in offers)[:10]
    title = f"سعر {q} في مصر — قارن {len(offers)} عرض من {len(stores)} متجر | قطعتك"
    desc = (f"أقل سعر لـ {q} دلوقتي {fmt(low['price'])} ج.م في {low['source']}. قارن أسعار "
            + "، ".join(stores[:6]) + " واختار الأرخص.")
    rows_html = []
    offers = [o for o in offers if str(o.get("product_url", "")).startswith(("https://", "http://"))]
    for i, o in enumerate(offers):
        lowest = (o.get("low_30") is not None and o.get("high_30") is not None
                  and float(o["price"]) <= float(o["low_30"]) and float(o["high_30"]) > float(o["price"]))
        badge = ' <span class="tag">أقل سعر في 30 يوم</span>' if lowest else ""
        img = (f'<img src="{html.escape(o["image_url"], quote=True)}" alt="" loading="lazy">'
               if str(o.get("image_url") or "").startswith("https://") else "")
        rows_html.append(
            f'<a class="o{" best" if i == 0 else ""}" href="{html.escape(o["product_url"], quote=True)}" rel="nofollow sponsored noopener" target="_blank">'
            f'{img}<div class="t">{html.escape(o["title"][:140])}<div class="s">{html.escape(o["source"])}{badge}</div></div>'
            f'<div class="p">{fmt(o["price"])} ج.م</div></a>')
    ld = {"@context": "https://schema.org", "@type": "Product", "name": q,
          "offers": {"@type": "AggregateOffer", "priceCurrency": "EGP", "lowPrice": float(low["price"]),
                     "highPrice": float(high["price"]), "offerCount": len(offers)}}
    if low.get("image_url"):
        ld["image"] = low["image_url"]
    compare_links.append((url, f"سعر {q}"))
    out = PAGE.format(title=html.escape(title), desc=html.escape(desc, quote=True), url=url,
                      image=html.escape(low.get("image_url") or f"{SITE}/og.png", quote=True),
                      ld=json.dumps(ld, ensure_ascii=False).replace("</", "<\\/"), h1=html.escape(f"سعر {q} في مصر"),
                      low=fmt(low["price"]), low_store=html.escape(low["source"]), count=len(offers), stores=len(stores),
                      high=fmt(high["price"]), updated=upd, offers="\n".join(rows_html),
                      app=f"{SITE}/?q={urllib.parse.quote(q)}", related="{related}")
    with open(os.path.join(WEB, "p", f"{pid}.html"), "w", encoding="utf-8") as f:
        f.write(out)
# Each page links to a few others (helps Google find them all).
for i, (q, _) in enumerate(compare):
    pid = hashlib.sha1(q.encode("utf-8")).hexdigest()[:10]
    others = [compare_links[(i + k) % len(compare_links)] for k in range(1, 9)] if len(compare_links) > 1 else []
    rel = link_list("مقارنات تانية", others)
    path = os.path.join(WEB, "p", f"{pid}.html")
    with open(path, encoding="utf-8") as f:
        body = f.read().replace("{related}", rel)
    with open(path, "w", encoding="utf-8") as f:
        f.write(body)
print(f"comparison pages: {len(compare)}")

blog = sorted(f[:-5] for f in os.listdir(os.path.join(WEB, "blog")) if f.endswith(".html")) if os.path.isdir(os.path.join(WEB, "blog")) else []
urls = [f"{SITE}/"] + store_urls + post_urls + [u for u, _ in compare_links] + [f"{SITE}/c/{c['id']}" for c in cats] + [f"{SITE}/l/{a['id']}" for a in ads] + \
       [f"{SITE}/blog/{b}" if b != "index" else f"{SITE}/blog/" for b in blog] + [f"{SITE}/about.html", f"{SITE}/contact.html", f"{SITE}/privacy.html", f"{SITE}/terms.html"]
with open(os.path.join(WEB, "sitemap.xml"), "w", encoding="utf-8") as f:
    f.write('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n')
    for u in urls:
        f.write(f"  <url><loc>{html.escape(u)}</loc></url>\n")
    f.write("</urlset>\n")
with open(os.path.join(WEB, "robots.txt"), "w", encoding="utf-8") as f:
    f.write(f"User-agent: *\nAllow: /\nDisallow: /i/\nSitemap: {SITE}/sitemap.xml\n")
print(f"sitemap: {len(urls)} urls")

# Home page: Arabic text, canonical and structured data so Google shows "قطعتك" in Arabic searches.
tops = [c for c in cats if not c.get("parent_id")]
home_desc = ("تطبيق قطعتك Qetaatak: خصومات وكوبونات لمتاجر وتطبيقات كتير ومقارنة أسعار قبل الشراء، وسوق عالمي "
             "لبيع وشراء أي حاجة — عربيات، موبايلات، عقارات، أثاث، وظائف ودروس. حمّل التطبيق وانزل إعلانك ببلاش.")
ld = {
    "@context": "https://schema.org",
    "@graph": [
        {"@type": "WebSite", "@id": f"{SITE}/#website", "url": f"{SITE}/", "name": "قطعتك",
         "alternateName": ["Qetaatak", "قطعتك | Qetaatak", "qetaatak.com", "تطبيق قطعتك"], "inLanguage": "ar-EG",
         "publisher": {"@id": f"{SITE}/#org"}},
        {"@type": "Organization", "@id": f"{SITE}/#org", "name": "قطعتك", "alternateName": "Qetaatak", "url": f"{SITE}/",
         "logo": f"{SITE}/icons/Icon-512.png", "email": "support@qetaatak.com",
         "sameAs": ["https://www.facebook.com/Qetaatak/", "https://www.instagram.com/qetaatak/",
                    "https://www.tiktok.com/@qetaatak", "https://youtube.com/@qatatak", "https://t.me/qetaatak",
                    "https://whatsapp.com/channel/0029VbES0mr2P59rgX8GKE1o",
                    "https://play.google.com/store/apps/details?id=com.Qetaatak"]},
        {"@type": "MobileApplication", "name": "قطعتك | Qetaatak", "operatingSystem": "ANDROID",
         "applicationCategory": "ShoppingApplication", "inLanguage": "ar",
         "offers": {"@type": "Offer", "price": "0", "priceCurrency": "EGP"},
         "installUrl": "https://play.google.com/store/apps/details?id=com.Qetaatak"},
    ],
}
home = seo_page("تطبيق قطعتك | Qetaatak — خصومات وكوبونات ومقارنة أسعار", home_desc, f"{SITE}/og.png", f"{SITE}/",
                "website", "تطبيق قطعتك — خصومات وكوبونات ومقارنة أسعار وسوق عالمي للبيع والشراء", home_desc,
                link_list("الأقسام", [(f"{SITE}/c/{c['id']}", c["name_ar"]) for c in tops]) +
                link_list("أحدث الإعلانات", [(f"{SITE}/l/{a['id']}", a["title"].strip()) for a in ads[:60]]) +
                link_list("مقارنات الأسعار", compare_links[:60]) +
                link_list("مقالات", [(f"{SITE}/blog/{b}" if b != "index" else f"{SITE}/blog/", b.replace("-", " ")) for b in blog]))
home = home.replace("</head>",
    '<link rel="alternate" hreflang="ar-EG" href="https://qetaatak.com/">\n'
    '<link rel="alternate" hreflang="x-default" href="https://qetaatak.com/">\n'
    '<meta name="keywords" content="قطعتك, تطبيق قطعتك, تحميل قطعتك, خصومات, كوبونات, بيع وشراء, اعلانات مبوبة مصر, قطع غيار عربيات, موبايلات مستعملة, مقارنة اسعار, كوبونات خصم, Qetaatak">\n'
    '<script type="application/ld+json">' + json.dumps(ld, ensure_ascii=False).replace("</", "<\\/") + '</script>\n</head>', 1)
with open(os.path.join(WEB, "index.html"), "w", encoding="utf-8") as f:
    f.write(home)
print("home page: Arabic text + structured data")
