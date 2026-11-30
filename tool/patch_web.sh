#!/usr/bin/env bash
# Website title, language, PWA name and icons (run after `flutter create --platforms web`)
set -e
sed -i 's#<title>[^<]*</title>#<title>قطعتك | Qetaatak — اشتري وبيع أي حاجة</title>#' web/index.html
sed -i 's#<meta name="description" content="[^"]*">#<meta name="description" content="قطعتك — اشتري وبيع أي حاجة في مصر، وقارن أسعار المتاجر في مكان واحد">#' web/index.html
sed -i 's#<html>#<html lang="ar" dir="rtl">#' web/index.html
sed -i 's/content="qetaatak"/content="قطعتك"/g' web/index.html
sed -i 's/"name": "[^"]*"/"name": "قطعتك | Qetaatak"/; s/"short_name": "[^"]*"/"short_name": "قطعتك"/; s/"theme_color": "[^"]*"/"theme_color": "#E8590C"/; s/"background_color": "[^"]*"/"background_color": "#F6F5F2"/' web/manifest.json
# Link preview (WhatsApp, Facebook...) for shared links
sed -i 's#</head>#  <meta property="og:site_name" content="قطعتك | Qetaatak">\n  <meta property="og:title" content="قطعتك | Qetaatak — بيع واشتري أي حاجة">\n  <meta property="og:description" content="إعلانات عربيات، عقارات، موبايلات، أجهزة، وظائف وأكتر في مصر. كلّم البايع على طول من غير ما تدي رقمك.">\n  <meta property="og:image" content="https://qatatak.web.app/og.png">\n  <meta property="og:type" content="website">\n  <meta name="twitter:card" content="summary_large_image">\n</head>#' web/index.html
cp store/feature-graphic-1024x500.png web/og.png
cp branding/web/favicon.png web/favicon.png
cp branding/web/icons/*.png web/icons/
cp branding/web/privacy.html web/privacy.html
echo "web patched"
