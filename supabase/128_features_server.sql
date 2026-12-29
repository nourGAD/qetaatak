-- New things that work now without an app update, listed in "مزايا قطعتك" (no push yet — one announcement
-- for everything goes out with 129 after the new app update is live). Safe to rerun.
insert into public.app_features (sort, announce, emoji, title_ar, title_en, body_ar, body_en) values
 (40, false, '⭐', 'أول إعلان ليك متميز 3 أيام ببلاش', 'Your first ad is featured free for 3 days',
  'أول إعلان تنزله على قطعتك بيظهر في الإعلانات المميزة 3 أيام من غير ما تدفع حاجة — عشان يتشاف أكتر ويتباع أسرع.',
  'The first ad you post on Qetaatak shows among featured ads for 3 days at no cost — more eyes, faster sale.'),
 (41, false, '🛡️', 'تنبيه الأمان في الشات', 'Safety tips in chat',
  'لو حد في الشات طلب تحويل فلوس مقدمًا أو كود تأكيد، بيوصلك تنبيه يحميك من النصب. ماتدفعش قبل ما تشوف الحاجة.',
  'If someone in a chat asks for money upfront or a verification code, you get a warning to protect you. Never pay before you see the item.'),
 (42, false, '📊', 'تقرير أسبوعي للبياعين', 'Weekly seller report',
  'كل جمعة بيوصلك ملخص: إعلاناتك اتشافت كام مرة وكام واحد كلمك، ونصايح تبيع أسرع.',
  'Every Friday you get a summary: how many views and chats your ads got, plus tips to sell faster.'),
 (43, false, '💰', 'السعر مكانه السعر', 'Price means price',
  'خانة السعر بقت ترفض أرقام الموبايل عشان الإعلانات تبقى واضحة ومحدش يتلخبط في السعر.',
  'The price box no longer accepts phone numbers, so prices stay clear for everyone.')
on conflict (title_ar) do nothing;

select json_build_object('features', (select count(*) from public.app_features));
