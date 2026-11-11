# قطعتك – Qetaatak

تطبيق أندرويد لبيع وشراء قطع غيار العربيات، الجديدة والمستعملة. الواجهة عربي وإنجليزي.

**التقنيات:** Flutter + Supabase (الباقة المجانية)

## الفيتشرز
- تقدر تتصفّح وتدوّر من غير تسجيل دخول
- تسجيل دخول بالإيميل، والدخول بجوجل اختياري
- التواصل مع البايع (شات، رقمه، واتساب) متاح للي عامل تسجيل دخول بس، والرقم مقفول من الداتابيز نفسها
- إضافة إعلان بلحد 6 صور، والصور بتتضغط على الموبايل قبل الرفع
- القسم والماركة والموديل وسنين الصنع والحالة (جديد/مستعمل) والسعر والمحافظة
- سيرش بالكلام، وفلاتر للقسم والماركة والموديل والسنة والسعر والمحافظة والحالة، وترتيب بالأحدث أو بالسعر
- شات مباشر بين المشتري والبايع (Realtime)، وزرار واتساب وزرار اتصال لو البايع حاطط رقمه
- المفضلة
- إعلاناتي: تعديل، وتعليم كمباع، وحذف
- الإبلاغ عن إعلان مخالف
- تبديل بين العربي (RTL) والإنجليزي من أي مكان في التطبيق
- تنبيهات 🔔 "نبّهني لما تنزل": أول ما حد ينزّل القطعة اللي بتدوّر عليها بيوصلك إيميل
- إيميل ترحيب بعد التسجيل، وإيميل "وحشتنا" لو المستخدم مدخلش من 14 يوم، والإيميلات بتوصل بلغة المستخدم
- المستخدم يقدر يقفل الإيميلات من "حسابي"

## هيكل المشروع
```
supabase/schema.sql      ← الداتابيز كلها: الجداول والأمان والصور وبيانات الماركات والأقسام
supabase/002_contact_and_notifications.sql ← قفل رقم البايع + التنبيهات + الإيميلات
supabase/functions/notify/index.ts         ← الكود اللي بيبعت الإيميلات (Edge Function)
supabase/admin_queries.sql ← استعلامات جاهزة: عدد المستخدمين، مين سجّل، الإحصائيات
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
   بعدها اعمل query جديدة، والصق `supabase/002_contact_and_notifications.sql` واضغط **Run**. لازم بالترتيب ده.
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

### 5) الإيميلات (مجانية: 300 إيميل في اليوم من Brevo)
1. اعمل حساب مجاني على [brevo.com](https://www.brevo.com).
   - من **Senders, Domains & Dedicated IPs** ضيف إيميل الإرسال وأكّده.
   - من **SMTP & API → API Keys** اعمل API key.
2. في Supabase، من **Edge Functions → Deploy a new function → Via Editor**:
   - سمّيها `notify` والصق كود `supabase/functions/notify/index.ts`.
   - **اقفل "Verify JWT"**، لأن الحماية معمولة بـ secret خاص.
3. من **Edge Functions → Secrets** ضيف:
   - `BREVO_API_KEY`: المفتاح اللي عملته في Brevo
   - `SENDER_EMAIL`: الإيميل اللي أكّدته في Brevo
   - `NOTIFY_SECRET`: أي كلمة سر طويلة إنت تألفها
4. ارجع للـ **SQL Editor** وشغّل السطرين دول، بعد ما تحط بياناتك مكان XXXX:
   ```sql
   select vault.create_secret('https://XXXX.supabase.co', 'project_url');
   select vault.create_secret('نفس NOTIFY_SECRET اللي فوق', 'notify_secret');
   ```
5. جرّب: اعمل حساب جديد في التطبيق، المفروض إيميل الترحيب يوصلك.

> **ملحوظة:** من غير دومين خاص، الإيميلات ممكن تروح Spam. لما التطبيق يكبر، اشتري دومين (حوالي 10 دولار في السنة) وأكّده في Brevo.

### 6) تشوف الداتا وعدد المستخدمين إزاي
- **مين سجّل:** من Supabase افتح **Authentication → Users**. هتلاقي كل الإيميلات، وطريقة التسجيل، وتاريخه، وآخر دخول.
- **الإعلانات والرسايل:** من **Table Editor** تقدر تفتح أي جدول وتعدّل أو تمسح.
- **الإحصائيات:** افتح `supabase/admin_queries.sql` وانسخ الاستعلام اللي محتاجه في **SQL Editor**. فيه عدد المستخدمين، والنشطين النهارده وفي آخر أسبوع، والتسجيلات كل يوم، والقطع اللي الناس بتدوّر عليها أكتر، والإعلانات المُبلَّغ عنها.

### 7) النشر على جوجل بلاي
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
- إشعارات على الموبايل بالرسايل الجديدة والتنبيهات (Firebase Cloud Messaging، مجاني ومن غير حد)
- تقييم البايعين وتوثيقهم
- إعلانات مميزة مدفوعة
- البحث برقم القطعة، والبحث بالصورة
- "اطلب قطعة": المشتري يكتب طلبه والتشاليح ترد عليه
