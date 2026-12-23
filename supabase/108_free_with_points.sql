-- Paid extras can also be earned for free (points, offers, using the app). Text of the guide features and their posts.
-- Safe to rerun.

update public.app_features set body_ar =
  'الإعلان المميز بيظهر فوق في القسم والرئيسية ويجيب مشاهدات أكتر بكتير. تقدر تاخده ببلاش: أول ما يبقى عندك 3 إعلانات بنميّزلك واحد 3 أيام 🎁، ولما توصل برونزي (100 نقطة) تاخد إعلان مميز مجاني، ومع العروض والمسابقات. ولو مستعجل: {feature7} ج لـ7 أيام أو {feature30} ج لـ30 يوم.',
  body_en =
  'Featured ads show at the top of the section and home page. Get it free: at 3 ads we feature one for 3 days 🎁, at Bronze (100 points) you get a free featured ad, and through offers and contests. In a hurry? {feature7} EGP for 7 days or {feature30} EGP for 30 days.'
where title_ar = 'ميّز إعلانك';

update public.app_features set body_ar =
  'ارفع إعلانك أول القسم ببلاش كل 7 أيام (المتاجر كل يوم). ومرات رفع زيادة بتاخدها هدية مع النقط والعروض. ولو عايز ترفع في أي وقت: باقة 5 مرات بـ{bump} ج.',
  body_en =
  'Bump your ad to the top for free every 7 days (stores daily). Extra bumps come as gifts with points and offers. To bump any time: 5 bumps for {bump} EGP.'
where title_ar = 'ارفع إعلانك لفوق';

update public.app_features set body_ar =
  'صفحة متجر بلينك باسمك (qetaatak.com/store/اسمك)، علامة متجر موثّق، إعلانات بلا حدود، رفع يومي، والمتابعين يوصلهم كل جديد. تقدر تاخده ببلاش: 3 أصحاب + أول إعلان = متجر موثّق، فضي (300 نقطة) شهر، ذهبي (700) 3 شهور، شريك (1500) دايماً. أو اشتراك: {store1} ج شهر، {store3} ج 3 شهور، {store12} ج سنة.',
  body_en =
  'A store page with a link in your name (qetaatak.com/store/yourname), a verified badge, unlimited ads, daily bumps, and followers get every new ad. Get it free: 3 friends + first ad = verified store, Silver (300 points) 1 month, Gold (700) 3 months, Partner (1500) forever. Or subscribe: {store1} EGP/month, {store3} EGP/3 months, {store12} EGP/year.'
where title_ar = 'المتجر الموثّق';

update public.app_features set body_ar =
  'كل ما تستخدم التطبيق وتشارك أكتر، بتاخد مزايا أكتر ببلاش. إعلان 10 نقط، صاحب تدعوه 50، تأكيد رقمك 20، تقييم 5، متابعة صفحاتنا 10.' || E'\n' ||
  '🥉 برونزي 100: إعلان مميز 3 أيام' || E'\n' || '🥈 فضي 300: متجر شهر' || E'\n' || '🥇 ذهبي 700: متجر 3 شهور' || E'\n' ||
  '💎 شريك 1500: متجر دايم' || E'\n' || '🚀 3 أصحاب + أول إعلان = متجر موثّق مجاناً' || E'\n' || 'ولسه جاي مزايا ومكافآت أكتر 🎁',
  body_en =
  'The more you use and share the app, the more you get for free. Ad 10 points, invited friend 50, phone verified 20, review 5, following our pages 10.' || E'\n' ||
  '🥉 Bronze 100: featured ad 3 days' || E'\n' || '🥈 Silver 300: store 1 month' || E'\n' || '🥇 Gold 700: store 3 months' || E'\n' ||
  '💎 Partner 1500: store forever' || E'\n' || '🚀 3 friends + first ad = free verified store' || E'\n' || 'More rewards are coming 🎁'
where title_ar = 'النقاط والمستويات';

-- A headline feature at the top of the list (quiet: no notification).
insert into public.app_features (sort, announce, emoji, title_ar, title_en, body_ar, body_en) values
 (0, false, '🎁', 'كل المزايا ممكن تاخدها ببلاش', 'Every extra can be yours for free',
  'التمييز والرفع والمتجر الموثّق مش لازم تدفع فيهم: بتاخدهم ببلاش بالنقط (إعلاناتك، دعوة أصحابك، تأكيد رقمك، التقييمات)، ومع عروض ومسابقات قطعتك. كل ما تشارك وتستخدم التطبيق أكتر، بتاخد مزايا أكتر — ولسه جاي مزايا تانية كتير. واللي مستعجل يقدر يدفع.',
  'Featuring, bumps and a verified store don''t have to cost you anything: earn them free with points (your ads, inviting friends, verifying your phone, reviews) and with Qetaatak offers and contests. The more you take part, the more you get — with more to come. If you are in a hurry, you can also pay.')
on conflict (title_ar) do nothing;

-- The headline post sits first in its section (still below today's posts in the main feed).
update public.posts set created_at = now() - interval '44 days' where section = 'qetaatak' and body like '🎁 كل المزايا%';

-- Keep the team posts in step with the new text.
update public.posts p set
  body = f.emoji || ' ' || private.fill_facts(f.title_ar) || E'\n\n' || private.fill_facts(f.body_ar),
  body_en = f.emoji || ' ' || private.fill_facts(f.title_en) || E'\n\n' || private.fill_facts(f.body_en)
from public.app_features f
where p.section = 'qetaatak' and p.as_brand
  and f.title_ar in ('ميّز إعلانك', 'ارفع إعلانك لفوق', 'المتجر الموثّق', 'النقاط والمستويات')
  and p.body like f.emoji || ' ' || private.fill_facts(f.title_ar) || '%';

select json_build_object('features', (select count(*) from public.app_features),
  'free_post', (select count(*) from public.posts where section = 'qetaatak' and body like '🎁 كل المزايا%'));
