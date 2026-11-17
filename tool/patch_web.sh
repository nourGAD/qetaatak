#!/usr/bin/env bash
# Website title, language, PWA name and icons (run after `flutter create --platforms web`)
set -e
sed -i 's#<title>[^<]*</title>#<title>قطعتك | Qetaatak — اشتري وبيع أي حاجة</title>#' web/index.html
sed -i 's#<meta name="description" content="[^"]*">#<meta name="description" content="قطعتك — اشتري وبيع أي حاجة في مصر، وقارن أسعار المتاجر في مكان واحد">#' web/index.html
sed -i 's#<html>#<html lang="ar" dir="rtl">#' web/index.html
sed -i 's/content="qetaatak"/content="قطعتك"/g' web/index.html
sed -i 's/"name": "[^"]*"/"name": "قطعتك | Qetaatak"/; s/"short_name": "[^"]*"/"short_name": "قطعتك"/; s/"theme_color": "[^"]*"/"theme_color": "#E8590C"/; s/"background_color": "[^"]*"/"background_color": "#F6F5F2"/' web/manifest.json
cp branding/web/favicon.png web/favicon.png
cp branding/web/icons/*.png web/icons/
cp branding/web/privacy.html web/privacy.html
echo "web patched"
