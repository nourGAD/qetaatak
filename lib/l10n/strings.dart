import 'package:flutter/widgets.dart';

import '../app_state.dart';

/// Simple bilingual string table (Arabic / English).
const Map<String, Map<String, String>> _strings = {
  'appName': {'ar': 'قطعتك', 'en': 'Qetaatak'},
  'tagline': {'ar': 'اشتري وبيع أي حاجة… من الناس ومن المتاجر', 'en': 'Buy and sell anything, from people and stores'},

  // Navigation
  'home': {'ar': 'الرئيسية', 'en': 'Home'},
  'search': {'ar': 'بحث', 'en': 'Search'},
  'sell': {'ar': 'بيع', 'en': 'Sell'},
  'chats': {'ar': 'الرسائل', 'en': 'Chats'},
  'account': {'ar': 'حسابي', 'en': 'Account'},

  // Auth
  'login': {'ar': 'تسجيل الدخول', 'en': 'Log in'},
  'signup': {'ar': 'إنشاء حساب', 'en': 'Sign up'},
  'logout': {'ar': 'تسجيل الخروج', 'en': 'Log out'},
  'email': {'ar': 'الإيميل', 'en': 'Email'},
  'password': {'ar': 'كلمة السر', 'en': 'Password'},
  'fullName': {'ar': 'الاسم', 'en': 'Full name'},
  'continueGoogle': {'ar': 'الدخول بحساب جوجل', 'en': 'Continue with Google'},
  'noAccount': {'ar': 'معندكش حساب؟ اعمل حساب', 'en': "Don't have an account? Sign up"},
  'haveAccount': {'ar': 'عندك حساب؟ سجّل دخول', 'en': 'Already have an account? Log in'},
  'checkEmail': {'ar': 'بعتنالك إيميل تأكيد، أكّد حسابك وبعدين سجّل دخول', 'en': 'We sent you a confirmation email. Confirm it, then log in.'},
  'loginRequired': {'ar': 'لازم تسجّل دخول الأول', 'en': 'Please log in first'},
  'loginToContinue': {'ar': 'سجّل دخول عشان تبيع وتكلم البايعين وتحفظ الإعلانات', 'en': 'Log in to sell, chat with sellers and save listings'},
  'invalidEmail': {'ar': 'اكتب إيميل صحيح', 'en': 'Enter a valid email'},
  'shortPassword': {'ar': 'كلمة السر 6 حروف على الأقل', 'en': 'Password must be at least 6 characters'},
  'or': {'ar': 'أو', 'en': 'or'},
  'forgotPassword': {'ar': 'نسيت كلمة السر؟', 'en': 'Forgot password?'},
  'resetPassword': {'ar': 'تغيير كلمة السر', 'en': 'Reset password'},
  'resetPasswordBody': {'ar': 'اكتب إيميلك وهنبعتلك كود تغيّر بيه كلمة السر', 'en': "Enter your email and we'll send you a code to reset your password"},
  'enterCodeAndPassword': {'ar': 'بعتنا كود على {email}. اكتبه واختار كلمة سر جديدة', 'en': 'We sent a code to {email}. Enter it and choose a new password'},
  'sendCode': {'ar': 'ابعتلي الكود', 'en': 'Send code'},
  'code': {'ar': 'الكود', 'en': 'Code'},
  'codeSent': {'ar': 'الكود اتبعت على إيميلك (بص في الـ Spam لو مش لاقيه)', 'en': 'Code sent to your email (check Spam if you cannot find it)'},
  'invalidCode': {'ar': 'اكتب الكود اللي وصلك', 'en': 'Enter the code you received'},
  'newPassword': {'ar': 'كلمة السر الجديدة', 'en': 'New password'},
  'saveNewPassword': {'ar': 'احفظ كلمة السر', 'en': 'Save password'},
  'passwordChanged': {'ar': 'كلمة السر اتغيّرت', 'en': 'Password changed'},
  'resendCode': {'ar': 'ابعت الكود تاني', 'en': 'Resend code'},
  'verify': {'ar': 'تأكيد', 'en': 'Verify'},
  'verifyEmailTitle': {'ar': 'أكّد إيميلك', 'en': 'Confirm your email'},
  'verifyEmailBody': {'ar': 'بعتنا كود على {email}، اكتبه هنا', 'en': 'We sent a code to {email}. Enter it here'},

  // Home
  'searchHint': {'ar': 'دوّر على أي حاجة… موبايل، كنبة، رادياتير', 'en': 'Search anything… phone, sofa, radiator'},
  'categories': {'ar': 'الأقسام', 'en': 'Categories'},
  'latest': {'ar': 'أحدث الإعلانات', 'en': 'Latest listings'},
  'noListings': {'ar': 'مفيش إعلانات لسه', 'en': 'No listings yet'},
  'noResults': {'ar': 'مفيش نتايج، جرّب تغيّر البحث أو الفلاتر', 'en': 'No results. Try changing your search or filters.'},
  'retry': {'ar': 'حاول تاني', 'en': 'Retry'},
  'error': {'ar': 'حصلت مشكلة', 'en': 'Something went wrong'},
  'all': {'ar': 'الكل', 'en': 'All'},

  // Filters
  'filters': {'ar': 'الفلاتر', 'en': 'Filters'},
  'apply': {'ar': 'تطبيق', 'en': 'Apply'},
  'reset': {'ar': 'مسح', 'en': 'Reset'},
  'category': {'ar': 'القسم', 'en': 'Category'},
  'make': {'ar': 'الماركة', 'en': 'Make'},
  'model': {'ar': 'الموديل', 'en': 'Model'},
  'year': {'ar': 'سنة الصنع', 'en': 'Year'},
  'yearFrom': {'ar': 'من سنة', 'en': 'Year from'},
  'yearTo': {'ar': 'لحد سنة', 'en': 'Year to'},
  'condition': {'ar': 'الحالة', 'en': 'Condition'},
  'new': {'ar': 'جديد', 'en': 'New'},
  'used': {'ar': 'مستعمل', 'en': 'Used'},
  'priceMin': {'ar': 'أقل سعر', 'en': 'Min price'},
  'priceMax': {'ar': 'أعلى سعر', 'en': 'Max price'},
  'governorate': {'ar': 'المحافظة', 'en': 'Governorate'},
  'sortBy': {'ar': 'الترتيب', 'en': 'Sort by'},
  'sortNewest': {'ar': 'الأحدث', 'en': 'Newest'},
  'sortPriceLow': {'ar': 'السعر: الأقل', 'en': 'Price: low to high'},
  'sortPriceHigh': {'ar': 'السعر: الأعلى', 'en': 'Price: high to low'},
  'any': {'ar': 'أي', 'en': 'Any'},

  // Listing
  'currency': {'ar': 'ج.م', 'en': 'EGP'},
  'description': {'ar': 'الوصف', 'en': 'Description'},
  'fits': {'ar': 'تركب على', 'en': 'Fits'},
  'seller': {'ar': 'البايع', 'en': 'Seller'},
  'chatSeller': {'ar': 'كلّم البايع', 'en': 'Chat with seller'},
  'whatsapp': {'ar': 'واتساب', 'en': 'WhatsApp'},
  'call': {'ar': 'اتصال', 'en': 'Call'},
  'report': {'ar': 'إبلاغ عن الإعلان', 'en': 'Report listing'},
  'reportReason': {'ar': 'سبب الإبلاغ', 'en': 'Reason'},
  'reportSent': {'ar': 'شكراً، هنراجع الإعلان', 'en': 'Thanks, we will review this listing'},
  'send': {'ar': 'إرسال', 'en': 'Send'},
  'cancel': {'ar': 'إلغاء', 'en': 'Cancel'},
  'sold': {'ar': 'اتباع', 'en': 'Sold'},
  'yourListing': {'ar': 'ده إعلانك', 'en': 'This is your listing'},
  'postedAgo': {'ar': 'اتنشر', 'en': 'Posted'},
  'share': {'ar': 'مشاركة', 'en': 'Share'},

  // Add / edit listing
  'addListing': {'ar': 'أضف إعلان', 'en': 'New listing'},
  'editListing': {'ar': 'تعديل الإعلان', 'en': 'Edit listing'},
  'photos': {'ar': 'الصور', 'en': 'Photos'},
  'addPhotos': {'ar': 'ضيف صور (لحد 6)', 'en': 'Add photos (up to 6)'},
  'camera': {'ar': 'الكاميرا', 'en': 'Camera'},
  'gallery': {'ar': 'المعرض', 'en': 'Gallery'},
  'partName': {'ar': 'اسم القطعة', 'en': 'Part name'},
  'price': {'ar': 'السعر', 'en': 'Price'},
  'publish': {'ar': 'انشر الإعلان', 'en': 'Publish'},
  'saveChanges': {'ar': 'احفظ التعديلات', 'en': 'Save changes'},
  'required': {'ar': 'مطلوب', 'en': 'Required'},
  'needPhoto': {'ar': 'ضيف صورة واحدة على الأقل', 'en': 'Add at least one photo'},
  'published': {'ar': 'الإعلان اتنشر', 'en': 'Listing published'},
  'saved': {'ar': 'اتحفظ', 'en': 'Saved'},
  'uploading': {'ar': 'بنرفع الصور...', 'en': 'Uploading photos...'},
  'optional': {'ar': 'اختياري', 'en': 'optional'},

  // Account
  'myListings': {'ar': 'إعلاناتي', 'en': 'My listings'},
  'favorites': {'ar': 'المفضلة', 'en': 'Favorites'},
  'editProfile': {'ar': 'تعديل البيانات', 'en': 'Edit profile'},
  'phone': {'ar': 'رقم الموبايل (واتساب)', 'en': 'Mobile (WhatsApp)'},
  'language': {'ar': 'اللغة', 'en': 'Language'},
  'arabic': {'ar': 'العربية', 'en': 'العربية'},
  'english': {'ar': 'English', 'en': 'English'},
  'markSold': {'ar': 'علّم كمباع', 'en': 'Mark as sold'},
  'markActive': {'ar': 'رجّعه متاح', 'en': 'Mark as available'},
  'edit': {'ar': 'تعديل', 'en': 'Edit'},
  'delete': {'ar': 'حذف', 'en': 'Delete'},
  'deleteConfirm': {'ar': 'متأكد إنك عايز تحذف الإعلان؟', 'en': 'Delete this listing?'},
  'noFavorites': {'ar': 'لسه محفظتش أي إعلان', 'en': 'No saved listings yet'},
  'noMyListings': {'ar': 'لسه منزلتش إعلانات', 'en': "You haven't posted anything yet"},
  'deleteAccount': {'ar': 'حذف الحساب', 'en': 'Delete account'},
  'deleteAccountConfirm': {'ar': 'هيتم مسح حسابك وكل إعلاناتك ورسايلك نهائياً، ومش هتقدر ترجّعهم. متأكد؟', 'en': 'Your account, listings and messages will be permanently deleted. This cannot be undone. Are you sure?'},
  'accountDeleted': {'ar': 'حسابك اتمسح', 'en': 'Your account was deleted'},
  'itemName': {'ar': 'اسم المنتج', 'en': 'Item name'},
  'needCategory': {'ar': 'اختار القسم الأول', 'en': 'Choose a category first'},
  'allOf': {'ar': 'كل', 'en': 'All of'},
  'sortRating': {'ar': 'الأعلى تقييماً', 'en': 'Top rated'},
  'fromStores': {'ar': 'من المتاجر الأونلاين', 'en': 'From online stores'},
  'fromPeople': {'ar': 'إعلانات الناس', 'en': 'Listings from people'},
  'storesNote': {'ar': 'الأسعار والتقييمات من المتاجر نفسها، والشراء بيتم على موقع المتجر. ممكن ناخد عمولة على المشتريات المؤهلة من أمازون (Amazon Associate).', 'en': 'Prices and ratings come from the stores; purchases happen on the store website. As an Amazon Associate we earn from qualifying purchases.'},
  'verifiedSeller': {'ar': 'بايع موثّق', 'en': 'Verified seller'},
  'verifiedOnly': {'ar': 'بايعين موثّقين بس', 'en': 'Verified sellers only'},
  'featured': {'ar': 'مميز', 'en': 'Featured'},
  'featuredListings': {'ar': 'إعلانات مميزة', 'en': 'Featured listings'},
  'featureListing': {'ar': 'ميّز إعلانك', 'en': 'Feature this listing'},
  'featureBody': {'ar': 'إعلانك هيظهر في أول الصفحة الرئيسية وفي قسمه، وعليه علامة "مميز". اختار المدة، وهنتواصل معاك على رقمك أو إيميلك عشان الدفع.', 'en': 'Your listing appears at the top of the home page and its category with a "Featured" badge. Pick a duration and we will contact you by phone or email for payment.'},
  'featureDays': {'ar': '{n} يوم', 'en': '{n} days'},
  'featureRequested': {'ar': 'وصلنا طلبك، وهنتواصل معاك قريب للدفع والتفعيل', 'en': 'Request received. We will contact you soon for payment and activation'},
  'searchIn': {'ar': 'دوّر في', 'en': 'Search in'},
  'beFirstToPost': {'ar': 'لسه مفيش إعلانات هنا. نزّل أول إعلان!', 'en': 'No listings here yet. Be the first to post!'},
  'searchStores': {'ar': 'دوّر في المتاجر الأونلاين', 'en': 'Search online stores'},
  'searchStoresMore': {'ar': 'هات نتايج أحدث من المتاجر', 'en': 'Get fresh store results'},
  'storesNone': {'ar': 'مالقيناش نتايج في المتاجر للبحث ده', 'en': 'No store results for this search'},
  'storesLimit': {'ar': 'وصلنا للحد اليومي للبحث في المتاجر، جرّب تاني بكرة', 'en': 'Daily store-search limit reached, try again tomorrow'},
  'storesError': {'ar': 'حصلت مشكلة في البحث في المتاجر', 'en': 'Store search failed'},
  'comparePrices': {'ar': 'قارن الأسعار', 'en': 'Compare prices'},
  'cheapest': {'ar': 'الأرخص', 'en': 'Cheapest'},
  'seePrice': {'ar': 'شوف السعر', 'en': 'See price'},
  'privacyPolicy': {'ar': 'سياسة الخصوصية', 'en': 'Privacy policy'},

  // Chat
  'noChats': {'ar': 'مفيش محادثات لسه', 'en': 'No conversations yet'},
  'typeMessage': {'ar': 'اكتب رسالة...', 'en': 'Type a message...'},
  'isStillAvailable': {'ar': 'السلام عليكم، القطعة لسه متاحة؟', 'en': 'Hi, is this part still available?'},

  // Contact gating
  'loginToContact': {'ar': 'سجّل دخول عشان تكلّم البايع وتشوف رقمه', 'en': 'Log in to contact the seller and see their number'},

  // Alerts ("notify me")
  'notifyMe': {'ar': 'نبّهني لما تنزل', 'en': 'Notify me when posted'},
  'notifyMeHint': {'ar': 'مش لاقي اللي بتدوّر عليه؟ هنبعتلك إيميل أول ما حد ينزّله', 'en': "Can't find it? We'll email you as soon as someone posts it"},
  'alertSaved': {'ar': 'تمام! هنبعتلك إيميل أول ما تنزل قطعة زي دي', 'en': "Done! We'll email you when a matching part is posted"},
  'myAlerts': {'ar': 'تنبيهاتي', 'en': 'My alerts'},
  'noAlerts': {'ar': 'معندكش تنبيهات. دوّر على قطعة واضغط 🔔 عشان نبلّغك أول ما تنزل', 'en': 'No alerts yet. Search for a part and tap 🔔 to be notified when it is posted'},
  'emailNotifications': {'ar': 'إشعارات الإيميل', 'en': 'Email notifications'},
  'emailNotificationsSub': {'ar': 'تنبيهات القطع والأخبار', 'en': 'Part alerts and updates'},
  'emptyAlert': {'ar': 'اكتب اسم القطعة أو اختار فلتر الأول', 'en': 'Type a part name or choose a filter first'},
  'upTo': {'ar': 'لحد', 'en': 'up to'},

  // Time
  'justNow': {'ar': 'دلوقتي', 'en': 'just now'},
  'minutesAgo': {'ar': 'من {n} دقيقة', 'en': '{n}m ago'},
  'hoursAgo': {'ar': 'من {n} ساعة', 'en': '{n}h ago'},
  'daysAgo': {'ar': 'من {n} يوم', 'en': '{n}d ago'},
};

extension Tr on BuildContext {
  String tr(String key, {Map<String, String>? args}) {
    final lang = AppState.of(this).locale.languageCode;
    var s = _strings[key]?[lang] ?? _strings[key]?['en'] ?? key;
    args?.forEach((k, v) => s = s.replaceAll('{$k}', v));
    return s;
  }

  bool get isAr => AppState.of(this).locale.languageCode == 'ar';

  /// Picks the Arabic or English column of a lookup row.
  String pick(String? ar, String? en) => (isAr ? ar : en) ?? ar ?? en ?? '';

  String timeAgo(DateTime t) {
    final d = DateTime.now().difference(t.toLocal());
    if (d.inMinutes < 1) return tr('justNow');
    if (d.inHours < 1) return tr('minutesAgo', args: {'n': '${d.inMinutes}'});
    if (d.inDays < 1) return tr('hoursAgo', args: {'n': '${d.inHours}'});
    return tr('daysAgo', args: {'n': '${d.inDays}'});
  }
}

/// Egypt's 27 governorates (key, Arabic, English).
const governorates = <(String, String, String)>[
  ('cairo', 'القاهرة', 'Cairo'),
  ('giza', 'الجيزة', 'Giza'),
  ('alexandria', 'الإسكندرية', 'Alexandria'),
  ('qalyubia', 'القليوبية', 'Qalyubia'),
  ('sharqia', 'الشرقية', 'Sharqia'),
  ('dakahlia', 'الدقهلية', 'Dakahlia'),
  ('gharbia', 'الغربية', 'Gharbia'),
  ('monufia', 'المنوفية', 'Monufia'),
  ('beheira', 'البحيرة', 'Beheira'),
  ('kafr_el_sheikh', 'كفر الشيخ', 'Kafr El Sheikh'),
  ('damietta', 'دمياط', 'Damietta'),
  ('port_said', 'بورسعيد', 'Port Said'),
  ('ismailia', 'الإسماعيلية', 'Ismailia'),
  ('suez', 'السويس', 'Suez'),
  ('faiyum', 'الفيوم', 'Faiyum'),
  ('beni_suef', 'بني سويف', 'Beni Suef'),
  ('minya', 'المنيا', 'Minya'),
  ('asyut', 'أسيوط', 'Asyut'),
  ('sohag', 'سوهاج', 'Sohag'),
  ('qena', 'قنا', 'Qena'),
  ('luxor', 'الأقصر', 'Luxor'),
  ('aswan', 'أسوان', 'Aswan'),
  ('red_sea', 'البحر الأحمر', 'Red Sea'),
  ('new_valley', 'الوادي الجديد', 'New Valley'),
  ('matrouh', 'مطروح', 'Matrouh'),
  ('north_sinai', 'شمال سيناء', 'North Sinai'),
  ('south_sinai', 'جنوب سيناء', 'South Sinai'),
];

String governorateName(BuildContext context, String? key) {
  if (key == null) return '';
  for (final g in governorates) {
    if (g.$1 == key) return context.pick(g.$2, g.$3);
  }
  return key;
}
