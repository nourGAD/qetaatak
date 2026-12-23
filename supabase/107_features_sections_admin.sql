-- Features list kept in the database (new ones are announced automatically), community sections the admin can add
-- (with a picture), an admins-only "مزايا وأخبار قطعتك" section, English text for team posts. Safe to rerun.

-- 1) Community sections live in a table.
create table if not exists public.social_sections (
  key        text primary key check (key ~ '^[a-z0-9_]{2,30}$'),
  name_ar    text not null,
  name_en    text not null,
  emoji      text not null default '💬',
  image_url  text,
  admin_only boolean not null default false,
  active     boolean not null default true,
  sort       int not null default 50,
  created_at timestamptz not null default now()
);
alter table public.social_sections enable row level security;
drop policy if exists "sections read" on public.social_sections;
create policy "sections read" on public.social_sections for select using (true);
revoke all on public.social_sections from anon, authenticated;
grant select on public.social_sections to anon, authenticated;
grant all on public.social_sections to service_role;

insert into public.social_sections (key, name_ar, name_en, emoji, sort, admin_only) values
  ('qetaatak', 'مزايا وأخبار قطعتك', 'Qetaatak news & features', '📣', 0, true),
  ('health', 'صحة وطب', 'Health', '🩺', 1, false),
  ('fitness', 'رياضة ولياقة', 'Sports & fitness', '💪', 2, false),
  ('cars', 'عربيات', 'Cars', '🚗', 3, false),
  ('food', 'أكل وطبخ', 'Food & cooking', '🍲', 4, false),
  ('tech', 'تقنية وموبايلات', 'Tech & phones', '📱', 5, false),
  ('home', 'بيت وديكور', 'Home & decor', '🏠', 6, false),
  ('pets', 'حيوانات أليفة', 'Pets', '🐾', 7, false),
  ('work', 'شغل ونصايح', 'Work & careers', '💼', 8, false),
  ('travel', 'سفر وخروجات', 'Travel & outings', '✈️', 9, false),
  ('general', 'دردشة عامة', 'General', '💬', 10, false)
on conflict (key) do nothing;

alter table public.posts drop constraint if exists posts_section_check;
alter table public.posts add column if not exists body_en text check (body_en is null or char_length(body_en) <= 3000);

-- Admin adds / edits a section (picture uploaded to social-media first).
create or replace function public.admin_save_section(p_key text, p_name_ar text, p_name_en text, p_emoji text,
                                                     p_image text, p_admin_only boolean, p_sort int)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  if p_image is not null and p_image !~ '/storage/v1/object/public/social-media/' then raise exception 'bad_media'; end if;
  insert into public.social_sections (key, name_ar, name_en, emoji, image_url, admin_only, sort)
  values (lower(p_key), p_name_ar, coalesce(nullif(p_name_en, ''), p_name_ar), coalesce(nullif(p_emoji, ''), '💬'),
          p_image, coalesce(p_admin_only, false), coalesce(p_sort, 50))
  on conflict (key) do update set name_ar = excluded.name_ar, name_en = excluded.name_en, emoji = excluded.emoji,
    image_url = coalesce(excluded.image_url, public.social_sections.image_url), admin_only = excluded.admin_only,
    sort = excluded.sort, active = true;
end; $$;
create or replace function public.admin_hide_section(p_key text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  update public.social_sections set active = false where key = p_key and key not in ('general', 'qetaatak');
end; $$;
revoke all on function public.admin_save_section(text, text, text, text, text, boolean, int), public.admin_hide_section(text) from public, anon;
grant execute on function public.admin_save_section(text, text, text, text, text, boolean, int), public.admin_hide_section(text) to authenticated;

-- 2) Post checks: the section must exist; admins-only sections and team posts need an admin (or the system).
create or replace function private.post_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare sys boolean := coalesce(current_setting('qetaatak.system', true), '') = '1';
begin
  if exists (select 1 from public.profiles where id = new.user_id and is_banned) then
    raise exception 'banned' using errcode = '42501';
  end if;
  if tg_table_name = 'posts' then
    if not exists (select 1 from public.social_sections s where s.key = new.section and s.active) then raise exception 'bad_section'; end if;
    if not sys and not private.is_admin()
       and (new.as_brand or exists (select 1 from public.social_sections s where s.key = new.section and s.admin_only)) then
      raise exception 'admins_only' using errcode = '42501';
    end if;
    if not sys and not new.as_brand and not public.take_rate('post:' || new.user_id, 10, 86400) then raise exception 'rate_limited'; end if;
    if new.video_url is not null and new.video_url !~ '/storage/v1/object/public/social-media/' then raise exception 'bad_media'; end if;
    if exists (select 1 from unnest(new.images) u where u !~ '/storage/v1/object/public/social-media/') then raise exception 'bad_media'; end if;
  else
    if new.as_brand and not sys and not private.is_admin() then raise exception 'admins_only' using errcode = '42501'; end if;
    if not new.as_brand and not public.take_rate('comment:' || new.user_id, 60, 3600) then raise exception 'rate_limited'; end if;
  end if;
  return new;
end; $$;
-- (brand_guard from 106 is now covered here)
drop trigger if exists posts_brand_guard on public.posts;
drop trigger if exists post_comments_brand_guard on public.post_comments;
grant insert (section, body, images, video_url, link_url, as_brand, body_en) on public.posts to authenticated;

-- 3) The features list (shown in "مزايا قطعتك"); {shops}, {coupons}… are filled with live numbers.
create table if not exists public.app_features (
  id         bigserial primary key,
  emoji      text not null default '✨',
  title_ar   text not null,
  title_en   text not null,
  body_ar    text not null,
  body_en    text not null,
  sort       int not null default 100,
  announce   boolean not null default true,
  active     boolean not null default true,
  created_at timestamptz not null default now()
);
create unique index if not exists app_features_title on public.app_features (title_ar);
alter table public.app_features enable row level security;
drop policy if exists "features read" on public.app_features;
create policy "features read" on public.app_features for select using (active);
revoke all on public.app_features from anon, authenticated;
grant select on public.app_features to anon, authenticated;
grant all on public.app_features to service_role;

create or replace function private.fill_facts(t text)
returns text language plpgsql stable security definer set search_path = public as $$
declare f jsonb := public.app_facts(); k text;
begin
  foreach k in array array['shops', 'coupons', 'coupon_stores', 'sections', 'subsections', 'jobs', 'news_sources', 'listings', 'users'] loop
    t := replace(t, '{' || k || '}', coalesce(f->>k, ''));
  end loop;
  return replace(replace(replace(replace(replace(replace(replace(t,
    '{feature7}', '50'), '{feature30}', '150'), '{bump}', '30'), '{store1}', '200'), '{store3}', '500'), '{store12}', '1500'), '{n}', '');
end; $$;

-- Each feature also becomes a team post in "مزايا وأخبار قطعتك"; new ones (announce) notify everyone.
create or replace function private.feature_posted()
returns trigger language plpgsql security definer set search_path = public as $$
declare author uuid; pid bigint;
begin
  select user_id into author from public.admins order by created_at nulls last limit 1;
  if author is null then return new; end if;
  perform set_config('qetaatak.system', '1', true);
  insert into public.posts (user_id, section, body, body_en, as_brand, created_at)
  values (author, 'qetaatak',
          new.emoji || ' ' || private.fill_facts(new.title_ar) || E'\n\n' || private.fill_facts(new.body_ar),
          new.emoji || ' ' || private.fill_facts(new.title_en) || E'\n\n' || private.fill_facts(new.body_en),
          true, case when new.announce then now() else now() - interval '45 days' + make_interval(mins => new.sort) end)
  returning id into pid;
  perform set_config('qetaatak.system', '', true);
  if new.announce then
    perform private.call_notify(jsonb_build_object('type', 'feature_announce', 'post_id', pid,
      'title_ar', new.emoji || ' جديد في قطعتك: ' || private.fill_facts(new.title_ar),
      'title_en', new.emoji || ' New on Qetaatak: ' || private.fill_facts(new.title_en),
      'body_ar', left(private.fill_facts(new.body_ar), 140), 'body_en', left(private.fill_facts(new.body_en), 140)));
  end if;
  return new;
end; $$;
drop trigger if exists feature_posted on public.app_features;
create trigger feature_posted after insert on public.app_features for each row execute function private.feature_posted();

-- Admin adds a feature from the app (it is announced to everyone).
create or replace function public.admin_add_feature(p_emoji text, p_title_ar text, p_title_en text, p_body_ar text, p_body_en text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  insert into public.app_features (emoji, title_ar, title_en, body_ar, body_en, sort, announce)
  values (coalesce(nullif(p_emoji, ''), '✨'), p_title_ar, coalesce(nullif(p_title_en, ''), p_title_ar), p_body_ar,
          coalesce(nullif(p_body_en, ''), p_body_ar), coalesce((select max(sort) + 1 from public.app_features), 1), true);
end; $$;
revoke all on function public.admin_add_feature(text, text, text, text, text) from public, anon;
grant execute on function public.admin_add_feature(text, text, text, text, text) to authenticated;

-- The current features (quiet: no notification; their posts are dated back so they don't flood the feed).
insert into public.app_features (sort, announce, emoji, title_ar, title_en, body_ar, body_en) values
 (1, false, '🛒', 'بيع واشتري ببلاش', 'Buy and sell for free',
  'نزّل إعلانك ببلاش في {sections} قسم و{subsections} قسم فرعي: عربيات وقطع غيار، موبايلات، عقارات، وظايف، خدمات، عيادات وصيدليات وأكتر.',
  'Post ads for free in {sections} sections and {subsections} subsections: cars and parts, phones, property, jobs, services, clinics and pharmacies and more.'),
 (2, false, '✨', 'اكتب الإعلان من الصورة', 'Write the ad from a photo',
  'صوّر الحاجة واضغط «✨ اكتب الإعلان من الصورة» والتطبيق بيكتبلك العنوان والوصف والقسم، وانت تراجع وتنشر.',
  'Take a photo and tap "✨ Fill the listing from the photo" — the app writes the title, description and section; you review and post.'),
 (3, false, '🔎', 'قارن الأسعار في {shops} متجر', 'Compare prices in {shops} shops',
  'لما تدور على حاجة بنجيبلك أسعارها من {shops} متجر وموقع (نون، أمازون، جوميا، بي تك، العزبي، فيزيتا وغيرهم) جنب إعلانات الناس، مع أرخص سعر وتاريخ السعر.',
  'Search once and see prices from {shops} shops and sites (noon, Amazon, Jumia, B.TECH, El Ezaby, Vezeeta and more) next to people''s ads, with the cheapest price and price history.'),
 (4, false, '🎟️', '{coupons} كوبون خصم شغال', '{coupons} live discount codes',
  'كوبونات من {coupon_stores} متجر، تنسخ الكود بضغطة. وفيه عروض البنوك وأحسن عروض الأسبوع كل جمعة على الإيميل.',
  'Codes from {coupon_stores} shops, copied in one tap. Plus bank offers and the week''s best deals by email every Friday.'),
 (5, false, '⭐', 'ميّز إعلانك', 'Feature your ad',
  'الإعلان المميز بيظهر فوق في القسم والرئيسية ويجيب مشاهدات أكتر بكتير: {feature7} ج لـ7 أيام أو {feature30} ج لـ30 يوم. وأول ما يبقى عندك 3 إعلانات بنميّزلك واحد ببلاش 3 أيام 🎁',
  'Featured ads show at the top of the section and home page: {feature7} EGP for 7 days or {feature30} EGP for 30 days. When you reach 3 ads we feature one free for 3 days 🎁'),
 (6, false, '⬆️', 'ارفع إعلانك لفوق', 'Bump your ad to the top',
  'ارفع إعلانك أول القسم ببلاش كل 7 أيام (المتاجر كل يوم)، أو باقة 5 مرات رفع في أي وقت بـ{bump} ج.',
  'Bump your ad to the top for free every 7 days (stores daily), or get 5 bumps any time for {bump} EGP.'),
 (7, false, '📊', 'إحصائيات إعلانك', 'Your ad stats',
  'من صفحة إعلانك اضغط «📊 إحصائيات الإعلان»: المشاهدات، اللي حفظوه، المحادثات، المكالمات، الواتساب والمشاركات.',
  'On your ad tap "📊 Ad stats": views, saves, chats, calls, WhatsApp taps and shares.'),
 (8, false, '🏪', 'المتجر الموثّق', 'Verified store',
  'صفحة متجر بلينك باسمك (qetaatak.com/store/اسمك)، علامة متجر موثّق، إعلانات بلا حدود، رفع يومي، والمتابعين يوصلهم كل جديد. {store1} ج شهر، {store3} ج 3 شهور، {store12} ج سنة.',
  'A store page with a link in your name (qetaatak.com/store/yourname), a verified badge, unlimited ads, daily bumps, and followers get every new ad. {store1} EGP/month, {store3} EGP/3 months, {store12} EGP/year.'),
 (9, false, '🏅', 'النقاط والمستويات', 'Points and levels',
  'إعلان 10 نقط، صاحب تدعوه 50، تأكيد رقمك 20، تقييم 5، متابعة صفحاتنا 10.' || E'\n' || '🥉 برونزي 100: إعلان مميز 3 أيام' || E'\n' || '🥈 فضي 300: متجر شهر' || E'\n' || '🥇 ذهبي 700: متجر 3 شهور' || E'\n' || '💎 شريك 1500: متجر دايم' || E'\n' || '🚀 3 أصحاب + أول إعلان = متجر موثّق مجاناً',
  'Ad 10 points, invited friend 50, phone verified 20, review 5, following our pages 10.' || E'\n' || '🥉 Bronze 100: featured ad 3 days' || E'\n' || '🥈 Silver 300: store 1 month' || E'\n' || '🥇 Gold 700: store 3 months' || E'\n' || '💎 Partner 1500: store forever' || E'\n' || '🚀 3 friends + first ad = free verified store'),
 (10, false, '📞', 'مكالمات مجانية من التطبيق', 'Free in-app calls',
  'كلّم البايع من التطبيق ببلاش ورقمك مش بيظهر، والمكالمة بتتسجل في المحادثة بمدتها، ولو فاتتك بيوصلك إشعار.',
  'Call sellers for free in the app without showing your number; every call is logged in the chat, and you get a notice for missed calls.'),
 (11, false, '💬', 'شات بصور وفويس واعرض سعر', 'Chat with photos, voice and offers',
  'ابعت صور وفويس نوت في الشات، واعرض سعر والبايع يوافق أو يرفض بضغطة، ولو وافق يقدر يحجزلك الإعلان.',
  'Send photos and voice notes, make a price offer the seller accepts or declines in one tap — and can reserve the ad for you.'),
 (12, false, '🗣️', 'مجتمع قطعتك', 'Qetaatak community',
  'بوستات وصور وفيديوهات لحد دقيقة ولينكات يوتيوب وتيك توك في أقسام كتير، لايك وكومنت، وأضف الناس وتابعهم — ولو تابعتوا بعض تبقوا أصدقاء.',
  'Posts, photos, 1-minute clips and YouTube/TikTok links in many sections, likes and comments, add and follow people — follow each other to become friends.'),
 (13, false, '💼', '{jobs}+ وظيفة', '{jobs}+ jobs',
  'وظايف في مصر والسعودية والإمارات وشغل من البيت، تنبيهات وظايف، ووظايف الأسبوع كل سبت على تليجرام، والشركات تنشر ببلاش.',
  'Jobs in Egypt, Saudi Arabia, the UAE and remote, job alerts, the week''s jobs every Saturday on Telegram, and companies post for free.'),
 (14, false, '📰', 'أخبار ودهب وعملات', 'News, gold and currencies',
  'أخبار بلدك الأول من {news_sources} مصدر، وأسعار الدهب وأسعار الدولار واليورو والريال بعملة بلدك.',
  'Your country''s news first from {news_sources} sources, plus gold prices and dollar, euro and riyal rates in your currency.'),
 (15, false, '🏥', 'عيادات وصيدليات', 'Clinics and pharmacies',
  'قسم للعيادات والصيدليات والمعامل ومراكز الأسنان والتمريض المنزلي، فيه إعلانات الناس وعروض من فيزيتا والعزبي والمختبر والبرج وغيرهم.',
  'A section for clinics, pharmacies, labs, dental centers and home nursing, with people''s ads and offers from Vezeeta, El Ezaby, Al Mokhtabar, Al Borg and more.'),
 (16, false, '🔔', 'تنبيهات البحث', 'Search alerts',
  'احفظ بحثك (مثلاً «كورولا 2018 أقل من 400 ألف») ويوصلك إشعار أول ما ينزل إعلان مناسب.',
  'Save a search (e.g. "Corolla 2018 under 400k") and get notified as soon as a matching ad appears.'),
 (17, false, '❤️', 'المفضلة والمتابعة', 'Favourites and following',
  'احفظ الإعلانات اللي عاجباك، وتابع البايعين والمتاجر علشان يوصلك كل جديد عندهم.',
  'Save ads you like and follow sellers and stores to get everything new from them.'),
 (18, false, '🖼️', 'شارك كصورة', 'Share as a picture',
  'زرار المشاركة بيعمل صورة جاهزة فيها الصورة والسعر وكود QR لواتساب وفيسبوك وإنستجرام — للإعلانات والمتاجر والبوستات.',
  'The share button makes a ready picture with the photo, price and a QR code for WhatsApp, Facebook and Instagram — for ads, stores and posts.'),
 (19, false, '🛡️', 'أمانك', 'Your safety',
  'علامة ✅ يعني الرقم متأكد، تقييمات البايعين، إبلاغ عن أي إعلان أو بوست، وحظر أي حد يضايقك.',
  '✅ means a verified phone; seller reviews, reporting any ad or post, and blocking anyone who bothers you.'),
 (20, false, '🌍', 'عربي وإنجليزي، تطبيق وموقع', 'Arabic and English, app and website',
  'التطبيق كله بالعربي والإنجليزي، وشغال على أندرويد وعلى الموقع qetaatak.com بنفس الحساب.',
  'The whole app works in Arabic and English, on Android and on qetaatak.com with the same account.')
on conflict (title_ar) do nothing;

-- 4) Missed / declined calls: the call line in the chat already sends a message notification (opens the chat),
--    so the separate "missed call" push is dropped.
create or replace function public.end_call(p_id uuid, p_status text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.calls; final text;
begin
  select * into c from public.calls where id = p_id and auth.uid() in (caller_id, callee_id);
  if c.id is null or c.status not in ('ringing', 'accepted') then return; end if;
  final := case
    when c.status = 'accepted' then 'ended'
    when p_status = 'declined' and auth.uid() = c.callee_id then 'declined'
    else 'missed' end;
  update public.calls set status = final, ended_at = now() where id = p_id;
end; $$;

select json_build_object('sections', (select count(*) from public.social_sections),
  'features', (select count(*) from public.app_features), 'feature_posts', (select count(*) from public.posts where section = 'qetaatak'));
