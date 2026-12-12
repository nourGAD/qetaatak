-- 043: public points (rank badge), automatic follow-up messages from "قطعتك", weekly report email to the admin.

-- ---------- Rank badge: anyone can see a seller's points ----------
create or replace function public.public_points(p_user uuid)
returns int language sql stable security definer set search_path = public as $$
  select (private.points_of(p_user)->>'points')::int;
$$;
revoke all on function public.public_points(uuid) from public;
grant execute on function public.public_points(uuid) to anon, authenticated;

-- ---------- Message kinds (so each automatic message goes out once) ----------
alter table public.support_messages add column if not exists kind text;
update public.support_messages set kind = 'welcome' where from_app and sent_by is null and kind is null;
create index if not exists support_messages_kind_idx on public.support_messages (user_id, kind);

create or replace function private.send_welcome(p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
declare p public.profiles; m text; t timestamptz := now();
begin
  select * into p from public.profiles where id = p_user;
  if p.id is null then return; end if;
  if exists (select 1 from public.support_messages where user_id = p_user and kind = 'welcome') then return; end if;
  foreach m in array private.welcome_messages(p.name, p.invite_code) loop
    insert into public.support_messages (user_id, from_app, sent_by, body, created_at, kind) values (p_user, true, null, m, t, 'welcome');
    t := t + interval '1 second';
  end loop;
end; $$;

create or replace function public.admin_send_welcome_all()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  perform private.assert_admin();
  for r in select p.id from public.profiles p
            where not p.is_banned
              and not exists (select 1 from public.support_messages s where s.user_id = p.id and s.kind = 'welcome')
  loop
    perform private.send_welcome(r.id);
    n := n + 1;
  end loop;
  return n;
end; $$;

-- One automatic message (with a push) from "قطعتك".
create or replace function private.auto_message(p_user uuid, p_kind text, p_body text)
returns void language plpgsql security definer set search_path = public as $$
declare mid bigint;
begin
  insert into public.support_messages (user_id, from_app, sent_by, body, kind) values (p_user, true, null, p_body, p_kind)
    returning id into mid;
  perform private.call_notify(jsonb_build_object('type', 'support', 'message_id', mid));
end; $$;

create or replace function private.first_name(n text) returns text language sql immutable as $$
  select coalesce(nullif(split_part(trim(coalesce(n, '')), ' ', 1), ''), 'صاحبنا');
$$;

-- Runs every day: nudges for people with no ad, people who stopped coming, and ads that got 5 views.
create or replace function private.followups()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  -- 3+ days after sign-up and still no ad.
  for r in select p.id, p.name from public.profiles p join auth.users u on u.id = p.id
            where u.created_at between now() - interval '10 days' and now() - interval '3 days'
              and not p.is_banned
              and not exists (select 1 from public.listings l where l.seller_id = p.id)
              and not exists (select 1 from public.support_messages s where s.user_id = p.id and s.kind = 'nudge_post')
            limit 300
  loop
    perform private.auto_message(r.id, 'nudge_post',
      'أهلاً ' || private.first_name(r.name) || ' 👋' || E'\n' ||
      'لسه ما نزّلتش أول إعلان! عندك حاجة مش محتاجها في البيت؟ صوّرها ونزّلها في دقيقة ببلاش.' || E'\n' ||
      'أو لو محتاج حاجة، انزل بوست "مطلوب" وخلّي البيّاعين يوصلولك 🔎' || E'\n' ||
      'وأول إعلان بيقرّبك من مهمة البداية والمتجر المجاني 🎁');
    n := n + 1;
  end loop;

  -- Not seen for a week (and not nudged in the last month).
  for r in select p.id, p.name from public.profiles p
            where p.last_seen_at between now() - interval '60 days' and now() - interval '7 days'
              and not p.is_banned
              and not exists (select 1 from public.support_messages s where s.user_id = p.id and s.kind = 'nudge_back'
                                and s.created_at > now() - interval '30 days')
            limit 300
  loop
    perform private.auto_message(r.id, 'nudge_back',
      'وحشتنا يا ' || private.first_name(r.name) || ' 🙂' || E'\n' ||
      'نزل إعلانات جديدة كتير من وقت ما دخلت آخر مرة، وفيه أقسام جديدة: مشاوير وتوصيل، خروجات ورحلات، رعاية الحيوانات، وساعدني في منطقتي.' || E'\n' ||
      'ادخل شوف الجديد، وفعّل تنبيه على أي حاجة بتدور عليها 🔔');
    n := n + 1;
  end loop;

  -- An active ad reached 5 views.
  for r in select l.id, l.title, l.seller_id, p.name
             from public.listings l join public.profiles p on p.id = l.seller_id
            where l.status = 'active'
              and (select count(*) from public.listing_views v where v.listing_id = l.id) >= 5
              and not exists (select 1 from public.support_messages s where s.user_id = l.seller_id and s.kind = 'views5:' || l.id)
            limit 300
  loop
    perform private.auto_message(r.seller_id, 'views5:' || r.id,
      'خبر حلو يا ' || private.first_name(r.name) || ' 👀' || E'\n' ||
      'إعلانك "' || left(r.title, 60) || '" اتشاف 5 مرات!' || E'\n' ||
      'نصيحة: صور واضحة وسعر مناسب بيخلّوا الناس تكلّمك أسرع. وتقدر تميّز الإعلان عشان يظهر فوق ⭐');
    n := n + 1;
  end loop;
  return n;
end; $$;

do $$ begin
  perform cron.unschedule('followups') where exists (select 1 from cron.job where jobname = 'followups');
  -- Every day at 18:00 Cairo (16:00 UTC).
  perform cron.schedule('followups', '0 16 * * *', 'select private.followups()');
end $$;

-- ---------- Weekly report to the admin (Friday 08:00 Cairo) ----------
create or replace function private.weekly_numbers()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'new_users',      (select count(*) from auth.users where created_at > now() - interval '7 days'),
    'users',          (select count(*) from auth.users),
    'android_new',    (select count(*) from public.app_devices where platform = 'android' and first_seen > now() - interval '7 days'),
    'android_active', (select count(*) from public.app_devices where platform = 'android' and last_seen > now() - interval '7 days'),
    'web_new',        (select count(*) from public.app_devices where platform = 'web' and first_seen > now() - interval '7 days'),
    'web_facebook',   (select count(*) from public.app_devices where platform = 'web' and source like 'f%b%' and first_seen > now() - interval '7 days'),
    'active_users',   (select count(*) from public.profiles where last_seen_at > now() - interval '7 days'),
    'new_listings',   (select count(*) from public.listings where created_at > now() - interval '7 days'),
    'active_listings',(select count(*) from public.listings where status = 'active'),
    'messages',       (select count(*) from public.messages where created_at > now() - interval '7 days'),
    'support_in',     (select count(*) from public.support_messages where not from_app and created_at > now() - interval '7 days'),
    'invites',        (select count(*) from public.profile_private where referred_at > now() - interval '7 days'),
    'rewards',        (select count(*) from public.reward_claims where created_at > now() - interval '7 days'),
    'store_requests', (select count(*) from public.store_requests where created_at > now() - interval '7 days'),
    'searches',       (select coalesce(sum(searches), 0) from public.app_daily where day > current_date - 7),
    'top_inviters',   (select coalesce(jsonb_agg(x), '[]') from (
                         select p.name, count(*) as n from public.profile_private r join public.profiles p on p.id = r.referred_by
                          where r.referred_at > now() - interval '7 days' group by p.name order by n desc limit 5) x),
    'top_posters',    (select coalesce(jsonb_agg(x), '[]') from (
                         select p.name, count(*) as n from public.listings l join public.profiles p on p.id = l.seller_id
                          where l.created_at > now() - interval '7 days' group by p.name order by n desc limit 5) x),
    'top_searches',   (select coalesce(jsonb_agg(x), '[]') from (
                         select query as name, sum(n) as n from public.search_terms where day > current_date - 7
                          group by query order by 2 desc limit 10) x),
    'top_categories', (select coalesce(jsonb_agg(x), '[]') from (
                         select c.name_ar as name, count(*) as n from public.listings l join public.categories c on c.id = l.category_id
                          where l.created_at > now() - interval '7 days' group by c.name_ar order by n desc limit 5) x)
  );
$$;

create or replace function private.weekly_report()
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.call_notify(jsonb_build_object('type', 'weekly_report', 'stats', private.weekly_numbers()));
end; $$;

do $$ begin
  perform cron.unschedule('weekly-report') where exists (select 1 from cron.job where jobname = 'weekly-report');
  perform cron.schedule('weekly-report', '0 6 * * 5', 'select private.weekly_report()');
end $$;

-- Admin: send the report now (to try it).
create or replace function public.admin_send_weekly_report()
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  perform private.weekly_report();
end; $$;
revoke all on function public.admin_send_weekly_report() from public, anon;
grant execute on function public.admin_send_weekly_report() to authenticated;

-- Welcome message 3 now carries the invite link.
create or replace function private.welcome_messages(p_name text, p_code text)
returns text[] language sql immutable as $$
  select array[
    'أهلاً بيك في قطعتك يا ' || coalesce(nullif(split_part(trim(coalesce(p_name, '')), ' ', 1), ''), 'صاحبنا') || ' 👋' || E'\n' ||
    'إحنا فريق قطعتك، ومبسوطين إنك معانا! قطعتك هو المكان اللي تبيع وتشتري وتطلب فيه أي حاجة في مصر، ببلاش.' || E'\n\n' ||
    'أهم الأقسام:' || E'\n' ||
    '🚗 عربيات وقطع غيار' || E'\n' ||
    '📱 موبايلات وإلكترونيات وأجهزة منزلية' || E'\n' ||
    '🏠 عقارات، وأثاث وفرش' || E'\n' ||
    '👗 أزياء وموضة، وعناية وجمال، وأطفال' || E'\n' ||
    '💼 وظائف، وتعليم وكورسات' || E'\n' ||
    '🛠️ خدمات وصنايعية، وساعدني في منطقتي (تصليح، تركيب، جنينة، مشاوير)' || E'\n' ||
    '🚙 مشاوير وتوصيل، وخروجات ورحلات، وسفر وتذاكر' || E'\n' ||
    '🐾 حيوانات أليفة، ورعاية الحيوانات وأنت مسافر' || E'\n' ||
    '🍲 أكل بيتي، وفواكه وخضار، ولحوم وألبان' || E'\n' ||
    '🧱 بناء وتشطيبات، ومعدات، ومكن صناعي' || E'\n' ||
    '🎁 ببلاش، وعروض وخصومات' || E'\n' ||
    'وأقسام تانية كتير تلاقيها في الصفحة الرئيسية.',

    'إزاي تستفيد من قطعتك ✨' || E'\n' ||
    '• نزّل إعلانك ببلاش في دقيقة، سواء بتبيع أو بتطلب حاجة محتاجها' || E'\n' ||
    '• دوّر مرة واحدة يطلعلك إعلانات الناس وأسعار المتاجر الكبيرة، وقارن بينهم' || E'\n' ||
    '• قسم "أقل من 100 / 200 / 500 جنيه" للحاجات الرخيصة' || E'\n' ||
    '• فعّل تنبيه على أي حاجة بتدور عليها، وأول ما تنزل يوصلك إشعار' || E'\n' ||
    '• كلّم البايع شات من غير ما تدي رقمك' || E'\n' ||
    '• أكّد رقمك على واتساب وخد علامة "رقم متأكد" عشان الناس تثق فيك' || E'\n' ||
    '• صفحة سفر تقارن أسعار الطيران والأتوبيسات والقطارات والفنادق',

    'عندنا عرض ليك 🎁' || E'\n' ||
    'اعمل حاجتين بس:' || E'\n' ||
    '1️⃣ ابعت لينك الدعوة بتاعك لـ 3 من أصحابك، ولما يسجّلوا منه الدعوة بتتحسب لوحدها:' || E'\n' ||
    'https://qatatak.web.app/i/' || coalesce(p_code, '') || E'\n' ||
    '   (أو يكتبوا كودك ' || coalesce(p_code, '') || ' من "حسابي ← عندك كود دعوة؟")' || E'\n' ||
    '2️⃣ انزل أول بوست في أي قسم، بيع أو طلب' || E'\n\n' ||
    'وساعتها نفعّلك متجر موثّق مجاناً وتبقى "شريك قطعتك" دايماً، وده بيظهر جنب اسمك في كل إعلاناتك 🤝' || E'\n' ||
    'لما تخلّص المهمة ادخل "حسابي ← نقاطي ورتبتي" واضغط "اطلب المكافأة".',

    'نقاطك ورتبتك 🏆' || E'\n' ||
    'كل حاجة بتعملها في قطعتك بتجمّعلك نقط:' || E'\n' ||
    '• كل إعلان تنزّله: 10 نقط' || E'\n' ||
    '• كل صاحب يسجّل بكودك: 50 نقطة' || E'\n' ||
    '• تأكيد رقمك: 20 نقطة' || E'\n' ||
    '• كل تقييم ياخده حسابك: 5 نقط' || E'\n\n' ||
    'والرتب والمكافآت:' || E'\n' ||
    '🥉 برونزي (100 نقطة): إعلان مميز مجاني 3 أيام' || E'\n' ||
    '🥈 فضي (300 نقطة): متجر شهر مجاناً' || E'\n' ||
    '🥇 ذهبي (700 نقطة): متجر 3 شهور مجاناً' || E'\n' ||
    '💎 شريك قطعتك (1500 نقطة): متجر دايم مجاناً وأولوية في الظهور' || E'\n\n' ||
    'تابع نقطك من "حسابي ← نقاطي ورتبتي". ولو عندك أي سؤال، ابعتلنا هنا في أي وقت 💬'
  ];
$$;
