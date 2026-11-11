# قطعتك – Qetaatak

تطبيق أندرويد لبيع وشراء قطع غيار العربيات، الجديدة والمستعملة. الواجهة عربي وإنجليزي.

**التقنيات:** Flutter + Supabase (الباقة المجانية)

## الفيتشرز
- تقدر تتصفّح وتدوّر من غير تسجيل دخول
- تسجيل دخول بالإيميل، والدخول بجوجل اختياري
- إضافة إعلان بلحد 6 صور، والصور بتتضغط على الموبايل قبل الرفع
- القسم والماركة والموديل وسنين الصنع والحالة (جديد/مستعمل) والسعر والمحافظة
- سيرش بالكلام، وفلاتر للقسم والماركة والموديل والسنة والسعر والمحافظة والحالة، وترتيب بالأحدث أو بالسعر
- شات مباشر بين المشتري والبايع (Realtime)، وزرار واتساب وزرار اتصال لو البايع حاطط رقمه
- المفضلة
- إعلاناتي: تعديل، وتعليم كمباع، وحذف
- الإبلاغ عن إعلان مخالف
- تبديل بين العربي (RTL) والإنجليزي من أي مكان في التطبيق

## هيكل المشروع
```
supabase/schema.sql      ← الداتابيز كلها: الجداول والأمان والصور وبيانات الماركات والأقسام
lib/
  main.dart              ← نقطة البداية
  config.dart            ← المفاتيح (بتتبعت وقت البيلد)
  l10n/strings.dart      ← كل نصوص العربي والإنجليزي + المحافظات
  repo.dart              ← كل التعامل مع Supabase
  models.dart, theme.dart, widgets.dart
  screens/               ← الشاشات
android/app/src/main/AndroidManifest.xml
.github/workflows/build-apk.yml   ← بيعمل APK أوتوماتيك على GitHub
docs/privacy-policy.html           ← سياسة الخصوصية (مطلوبة لجوجل بلاي)
```

---

## خطوات التشغيل

### 1) Supabase (مجاني)
1. اعمل حساب على [supabase.com](https://supabase.com) وبعدين **New project**.
2. افتح **SQL Editor** ثم **New query**، والصق ملف `supabase/schema.sql` كله واضغط **Run**.
3. من **Authentication → Sign In / Providers → Email**:
   - وإنت بتجرّب، اقفل **Confirm email** عشان تدخل على طول.
   - قبل النشر رجّعه تاني.
4. من **Project Settings → API** خد **Project URL** و **anon public key**.

### 2) شغّل التطبيق على موبايلك
محتاج [Flutter](https://docs.flutter.dev/get-started/install) نسخة 3.29 أو أحدث، وAndroid Studio.

```bash
cd qetaatak
flutter create . --org com.qetaatak --project-name qetaatak --platforms android   # مرة واحدة بس، بيكمّل ملفات أندرويد
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=https://XXXX.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=eyJ...
```

### 3) أو اعمل APK من غير ما تنزّل حاجة (GitHub Actions)
1. ارفع الفولدر على ريبو جديد في GitHub.
2. من **Settings → Secrets and variables → Actions** ضيف `SUPABASE_URL` و `SUPABASE_ANON_KEY`.
3. أي Push على `main` هيعمل APK، وتلاقيه في تاب **Actions** تحت **Artifacts**.

### 4) الدخول بجوجل (اختياري)
1. في [Google Cloud Console](https://console.cloud.google.com/apis/credentials) اعمل:
   - **OAuth client ID** من نوع **Web application**، وده اللي هتستخدمه في الخطوة الجاية.
   - **OAuth client ID** من نوع **Android**، فيه الـ package name `com.qetaatak.qetaatak` والـ SHA-1 بتاعك. هتجيبه بأمر `cd android && ./gradlew signingReport`.
2. في Supabase، من **Authentication → Providers → Google**، فعّله وحط الـ Web Client ID والـ Secret.
3. شغّل التطبيق ومعاه `--dart-define=GOOGLE_WEB_CLIENT_ID=xxxx.apps.googleusercontent.com`.

لو مبعتّش الـ ID ده، زرار جوجل مش هيظهر، والدخول بالإيميل هيشتغل عادي.

### 5) النشر على جوجل بلاي
1. اعمل حساب [Play Console](https://play.google.com/console)، بـ 25 دولار مرة واحدة.
2. اعمل upload key واعمل `flutter build appbundle --release ...` بنفس الـ dart-defines.
3. ارفع `docs/privacy-policy.html` على GitHub Pages مثلاً، وحط اللينك في Play Console.
4. الحسابات الشخصية الجديدة لازم تعمل **Closed testing** فيه 12 تستر لمدة 14 يوم قبل Production.

---

## حدود الباقة المجانية في Supabase
- داتابيز 500 MB
- 1 GB تخزين صور، ولأن الصور بتتضغط لحوالي 150 KB، ده يشيل حوالي 6,000 صورة
- 50,000 مستخدم نشط في الشهر
- المشروع بيقف لو فضل أسبوع من غير أي استخدام، وبترجّعه بضغطة من الداشبورد

## بعد النسخة الأولى
- إشعارات بالرسايل الجديدة (Firebase Cloud Messaging)
- تقييم البايعين وتوثيقهم
- إعلانات مميزة مدفوعة
- البحث برقم القطعة، والبحث بالصورة
- "اطلب قطعة": المشتري يكتب طلبه والتشاليح ترد عليه
