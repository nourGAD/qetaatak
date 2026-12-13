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
    f"{URL}/rest/v1/listings?select=id,title,price,description,listing_images(url,sort_order)"
    "&status=in.(active,reserved)&order=id.desc&limit=3000",
    headers={"apikey": KEY, "Authorization": f"Bearer {KEY}"})
ads = json.load(urllib.request.urlopen(req, timeout=60))
page = open(os.path.join(WEB, "index.html"), encoding="utf-8").read()

def meta(prop, value):
    return f'<meta property="{prop}" content="{html.escape(value, quote=True)}">'


def seo_page(title, desc, image, url, kind, heading, body_text):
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
    out = out.replace("</body>", f"<noscript>{text}</noscript>\n</body>", 1)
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
for c in cats:
    name = c["name_ar"]
    desc = f"إعلانات {name} في مصر على قطعتك: بيع واشتري واطلب ببلاش، وقارن أسعار المتاجر. ({c['name_en']})"
    out = seo_page(f"{name} | قطعتك", desc, f"{SITE}/og.png", f"{SITE}/c/{c['id']}", "website", name, desc)
    with open(os.path.join(WEB, "c", f"{c['id']}.html"), "w", encoding="utf-8") as f:
        f.write(out)
print(f"section pages: {len(cats)}")

# Sitemap + robots for Google.
blog = sorted(f[:-5] for f in os.listdir(os.path.join(WEB, "blog")) if f.endswith(".html")) if os.path.isdir(os.path.join(WEB, "blog")) else []
urls = [f"{SITE}/"] + [f"{SITE}/c/{c['id']}" for c in cats] + [f"{SITE}/l/{a['id']}" for a in ads] + \
       [f"{SITE}/blog/{b}" if b != "index" else f"{SITE}/blog/" for b in blog] + [f"{SITE}/privacy.html", f"{SITE}/terms.html"]
with open(os.path.join(WEB, "sitemap.xml"), "w", encoding="utf-8") as f:
    f.write('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n')
    for u in urls:
        f.write(f"  <url><loc>{html.escape(u)}</loc></url>\n")
    f.write("</urlset>\n")
with open(os.path.join(WEB, "robots.txt"), "w", encoding="utf-8") as f:
    f.write(f"User-agent: *\nAllow: /\nDisallow: /i/\nSitemap: {SITE}/sitemap.xml\n")
print(f"sitemap: {len(urls)} urls")
