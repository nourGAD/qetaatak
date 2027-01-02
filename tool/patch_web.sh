#!/usr/bin/env bash
# Website title, language, PWA name and icons (run after `flutter create --platforms web`)
set -e
sed -i 's#<title>[^<]*</title>#<title>قطعتك | Qetaatak — اشتري وبيع أي حاجة</title>#' web/index.html
sed -i 's#<meta name="description" content="[^"]*">#<meta name="description" content="قطعتك — اشتري وبيع وقارن أسعار المتاجر حول العالم في مكان واحد">#' web/index.html
sed -i 's#<html>#<html lang="ar" dir="rtl">#' web/index.html
sed -i 's/content="qetaatak"/content="قطعتك"/g' web/index.html
sed -i 's/"name": "[^"]*"/"name": "قطعتك | Qetaatak"/; s/"short_name": "[^"]*"/"short_name": "قطعتك"/; s/"theme_color": "[^"]*"/"theme_color": "#E8590C"/; s/"background_color": "[^"]*"/"background_color": "#F6F5F2"/' web/manifest.json
# Impact publisher website verification.
sed -i "s#</head>#  <meta name='impact-site-verification' value='4ecbfcae-ff12-4b93-a9b4-9b8f36ff58d7'>\n</head>#" web/index.html
# Link preview (WhatsApp, Facebook...) for shared links
sed -i 's#</head>#  <meta property="og:site_name" content="قطعتك | Qetaatak">\n  <meta property="og:title" content="قطعتك | Qetaatak — بيع واشتري أي حاجة">\n  <meta property="og:description" content="إعلانات عربيات، عقارات، موبايلات، أجهزة، وظائف وأكتر، مع عروض ومقارنات من متاجر حول العالم. كلّم البايع على طول من غير ما تدي رقمك.">\n  <meta property="og:image" content="https://qetaatak.com/og.png">\n  <meta property="og:type" content="website">\n  <meta name="twitter:card" content="summary_large_image">\n</head>#' web/index.html
cp store/feature-graphic-1024x500.png web/og.png
cp branding/web/favicon.png web/favicon.png
cp branding/web/icons/*.png web/icons/
cp branding/web/privacy.html web/privacy.html
cp branding/web/about.html web/about.html
cp branding/web/contact.html web/contact.html
cp branding/web/terms.html web/terms.html
cp branding/web/invite.html web/invite.html
cp branding/web/invite.js web/invite.js
cp branding/web/get.html web/get.html
cp branding/web/get.js web/get.js
cp branding/web/splash.js web/splash.js
cp branding/web/app-ads.txt web/app-ads.txt
cp branding/web/ads.txt web/ads.txt
mkdir -p web/arcade
cp branding/web/arcade/* web/arcade/
python3 tool/arcade_strings.py web/arcade/strings.js
rm -rf web/blog && cp -r branding/web/blog web/blog
echo "web patched"
# PWA install text
sed -i 's/"description": "[^"]*"/"description": "قطعتك — اشتري وبيع وقارن أسعار المتاجر عالميًا"/' web/manifest.json
# Loading screen (logo + "بيحمل") until the app draws its first frame, instead of a white page.
sed -i 's#<body>#<body>\n  <div id="splash" style="position:fixed;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;background:\#F6F5F2;font-family:sans-serif;z-index:9">\n    <img src="icons/Icon-192.png" width="96" height="96" style="border-radius:22px" alt="">\n    <div style="margin-top:14px;font-size:20px;font-weight:800;color:\#E8590C">قطعتك</div>\n    <div style="margin-top:8px;font-size:14px;color:\#777">بيحمل…</div>\n  </div>\n  <script src="/splash.js"></script>#' web/index.html
# Admitad (Mitgo) website ownership verification.
sed -i 's#</head>#  <meta name="mitgo-verification" content="6623636d-e248-4ead-b19e-906630a886b7" />\n</head>#' web/index.html
# Google AdSense (website ads + site verification).
sed -i 's#</head>#  <script async src="https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=ca-pub-7843686108266343" crossorigin="anonymous"></script>\n</head>#' web/index.html
