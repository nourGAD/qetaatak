-- Run ONLY after the new app update is live on Google Play and the App Store.
-- Lists the new app features in "مزايا قطعتك" and sends ONE announcement to everyone. Safe to rerun.
insert into public.app_features (sort, announce, emoji, title_ar, title_en, body_ar, body_en) values
 (44, false, '🔄', 'انقل إعلانك من OLX أو أي موقع', 'Move your ad from OLX or any site',
  'عندك إعلان على OLX (دوبيزل) أو السوق المفتوح أو فيسبوك؟ من «أضف إعلان» الزق اللينك أو صوّر الإعلان Screenshot، والصور والعنوان والوصف والسعر يتملوا لوحدهم. راجع ودوس انشر.',
  'Have an ad on OLX (dubizzle), OpenSooq or Facebook? In "Add ad" paste the link or a screenshot — photos, title, description and price fill in by themselves. Check and post.'),
 (45, false, '📑', 'ارفع منتجاتك كلها من Excel', 'Upload all your items from Excel',
  'للمحلات واللي عندهم منتجات كتير: نزّل نموذج Excel، املاه، وارفعه — كل صف يبقى إعلان. الصور بالروابط أو تضيفها بعدين. من «إعلاناتي» ← أيقونة الجدول.',
  'For shops and big sellers: download the Excel template, fill it and upload it — each row becomes an ad. Photos by link or add them later. "My ads" → the table icon.'),
 (46, false, '📈', 'السعر ده كويس؟', 'Is this price good?',
  'في صفحة كل إعلان بقى فيه شريط بيقارن السعر بالإعلانات المشابهة: لقطة، مناسب، ولا أعلى من المعتاد.',
  'Each ad page now compares its price with similar ads: great deal, fair, or above usual.'),
 (49, false, '🎬', 'فيديو قصير في الإعلان', 'Short video on ads',
  'في العربيات والشقق والموبايلات تقدر تضيف فيديو 15 ثانية للإعلان — لفّة حوالين الحاجة بتطمّن المشتري وبتبيع أسرع.',
  'Cars, flats and phones can carry a 15-second video — a quick walk-around reassures buyers and sells faster.'),
 (50, false, '🧭', 'إزاي تنزل إعلان', 'How to post an ad',
  'أول مرة؟ في صفحة «أضف إعلان» دوس «شوف إزاي» وهتلاقي الخطوات بالصور.',
  'First time? On "Add ad" tap "See how" for the steps with pictures.'),
 (47, false, '📞', 'مكالمات الآيفون أحسن', 'Better iPhone calls',
  'المكالمات على الآيفون بقت ترد من أول مرة وتفتح على طول.',
  'Calls on iPhone now connect on the first answer.'),
 (48, true, '🚀', 'جديد: انقل إعلانك من OLX في دقيقة', 'New: move your ad from OLX in a minute',
  'الزق لينك إعلانك من OLX أو أي موقع (أو Screenshot) والإعلان يتنقل لوحده بصوره 🔄 + رفع منتجات كتير من Excel + فيديو 15 ثانية للعربيات والشقق والموبايلات 🎬 + «السعر ده كويس؟» + أول إعلان متميز 3 أيام ببلاش ⭐. حدّث التطبيق وجرّب!',
  'Paste your ad link from OLX or any site (or a screenshot) and it moves over with its photos 🔄 + Excel bulk upload + 15-second videos for cars, flats and phones 🎬 + "Is this price good?" + your first ad featured free for 3 days ⭐. Update and try it!')
on conflict (title_ar) do nothing;

-- A personal message to people who joined but never posted: the easiest way to start.
select private.auto_message(p.id, 'import_invite',
  'عندك حاجة معروضة على OLX أو فيسبوك؟ انقلها لقطعتك في دقيقة: من «أضف إعلان» الزق اللينك أو صورة الإعلان، وكل حاجة تتملى لوحدها. وأول إعلان ليك يتميز 3 أيام ببلاش ⭐')
  from public.profiles p
 where not exists (select 1 from public.listings l where l.seller_id = p.id)
   and not exists (select 1 from public.support_messages m where m.user_id = p.id and m.kind = 'import_invite');

select json_build_object('features', (select count(*) from public.app_features));
