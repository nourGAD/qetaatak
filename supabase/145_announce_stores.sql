-- 145: the new update is live on Google Play and the App Store — list its features in «مزايا قطعتك» and send
-- ONE announcement to everybody (asks them to update). Safe to rerun.
insert into public.app_features (sort, announce, emoji, title_ar, title_en, body_ar, body_en) values
 (51, false, '🏪', 'افتح متجرك ببلاش', 'Open your store free',
  'من «حسابي» ← افتح متجرك ببلاش: متجرك يتفتح على طول، ولو وصلت 30 منتج أو 15 متابع يبقى ببلاش على طول.',
  'Account → Open your store free: it opens right away, and stays free for good at 30 products or 15 followers.'),
 (52, false, '📱', 'صفحة متجر كاملة + QR', 'Full store page + QR',
  'لينك وQR لمتجرك، وصفحات السوشيال، والعنوان والخريطة، وبحث وأقسام جوه المتجر.',
  'Store link and QR, social pages, address and map, plus search and sections inside the store.'),
 (53, false, '🛒', 'اطلب كذا منتج مرة واحدة', 'Order several items at once',
  'في صفحة أي متجر دوس 🛒 على المنتجات، والطلب يوصل البائع جاهز بالإجمالي في الشات.',
  'On any store page tap 🛒 on items — the order reaches the seller in chat with the total.'),
 (54, false, '⭐', 'تمييز مجاني للمتاجر كل شهر', 'Free monthly features for stores',
  'كل متجر يميّز منتج 3 أيام ببلاش مرتين في الشهر، من إحصائيات الإعلان.',
  'Every store features a product for 3 days, free, twice a month — from the ad stats.'),
 (55, false, '📦', 'أرشف منتج لحد ما يتوفر', 'Archive an item until it’s back',
  'غيّر حالة الإعلان لـ «مأرشف» فيستخبى عن الناس، ورجّعه «متاح» في أي وقت.',
  'Set an ad to “Archived” to hide it, and back to “Available” anytime.'),
 (56, false, '🗑️', 'امسح رسالة أو الشات كله', 'Delete a message or a whole chat',
  'ضغطة طويلة على رسالتك تمسحها، أو من قايمة الشات «امسح الشات» عندك وعند التاني.',
  'Long-press your message to delete it, or “Delete chat” from the chat menu for both sides.'),
 (57, false, '🔔', 'إشعارات الآيفون اتصلحت', 'iPhone notifications fixed',
  'بعد التحديث هتوصلك إشعارات الرسايل والعروض على الآيفون عادي.',
  'After updating, message and deal notifications arrive on iPhone as expected.'),
 (58, true, '🎉', 'تحديث جديد: افتح متجرك ببلاش 🏪', 'New update: open your store free 🏪',
  'حدّث قطعتك دلوقتي وشوف الجديد: متجرك ببلاش بلينك وQR، اطلب كذا منتج مرة واحدة، أرشف منتجاتك، امسح الشات، وشكل السنة الجديدة 🎉 — ومستخدمين الآيفون: حدّثوا عشان توصلكم الإشعارات 🔔',
  'Update Qetaatak now: your free store with link and QR, order several items at once, archive items, delete chats, and a New Year look 🎉 — iPhone users: update to get notifications 🔔')
on conflict (title_ar) do nothing;

select json_build_object('features', (select count(*) from public.app_features));
