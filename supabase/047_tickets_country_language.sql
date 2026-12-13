-- 047: Tickets & Coupons section; each user's country; welcome / follow-up messages in the user's language.

-- ---------- Tickets & Coupons ----------
select private.add_category('تذاكر وكوبونات',                     'Tickets & Coupons',              null,                'ticket', 8);
select private.add_category('تذاكر حفلات وعروض',                  'Concert & Show Tickets',         'Tickets & Coupons', 'ticket', 1);
select private.add_category('تذاكر ماتشات',                       'Match Tickets',                  'Tickets & Coupons', 'sports', 2);
select private.add_category('سينما ومسرح',                        'Cinema & Theatre',               'Tickets & Coupons', 'movie',  3);
select private.add_category('كوبونات خصم',                        'Discount Coupons',               'Tickets & Coupons', 'tag',    4);
select private.add_category('كروت هدايا وقسائم شراء',             'Gift Cards & Vouchers',          'Tickets & Coupons', 'gift',   5);
select private.add_category('اشتراكات (جيم، نادي، منصات)',        'Memberships & Subscriptions',    'Tickets & Coupons', 'card',   6);
select private.add_category('تذاكر وحجوزات للتنازل',              'Bookings to Transfer',           'Tickets & Coupons', 'swap',   7);
select private.add_category('تذاكر وكوبونات تانية',               'Other Tickets & Coupons',        'Tickets & Coupons', 'ticket', 8);

-- ---------- Country ----------
alter table public.app_devices add column if not exists country text;
alter table public.profiles add column if not exists country text;

create or replace function public.track_open(p_device text, p_platform text default null, p_version text default null,
                                             p_source text default null)
returns void language plpgsql security definer set search_path = public as $$
declare d text := private.clean_device(p_device); cc text := public.request_country();
begin
  if d is null then return; end if;
  if cc in ('XX', 'T1') then cc := null; end if;
  insert into public.app_devices (device_id, user_id, platform, version, source, country)
    values (d, auth.uid(), left(p_platform, 20), left(p_version, 20), nullif(left(lower(p_source), 40), ''), cc)
  on conflict (device_id) do update
    set last_seen = now(),
        user_id   = coalesce(auth.uid(), app_devices.user_id),
        platform  = coalesce(excluded.platform, app_devices.platform),
        version   = coalesce(excluded.version, app_devices.version),
        source    = coalesce(app_devices.source, excluded.source),
        country   = coalesce(excluded.country, app_devices.country);
  insert into public.app_daily (day, device_id, opens) values (private.cairo_today(), d, 1)
  on conflict (day, device_id) do update set opens = least(app_daily.opens + 1, 500);
end; $$;
grant execute on function public.track_open(text, text, text, text) to anon, authenticated;

-- ---------- Welcome messages in English ----------
create or replace function private.welcome_messages_en(p_name text, p_code text)
returns text[] language sql immutable as $$
  select array[
    'Welcome to Qetaatak, ' || coalesce(nullif(split_part(trim(coalesce(p_name, '')), ' ', 1), ''), 'friend') || ' 👋' || E'\n' ||
    'We are the Qetaatak team and we are happy to have you! Qetaatak is where you buy, sell and ask for anything, free.' || E'\n\n' ||
    'Main sections:' || E'\n' ||
    '🚗 Vehicles & parts' || E'\n' ||
    '📱 Phones, electronics & home appliances' || E'\n' ||
    '🏠 Real estate, furniture & home' || E'\n' ||
    '👗 Fashion, beauty & kids' || E'\n' ||
    '💼 Jobs, education & courses' || E'\n' ||
    '🛠️ Services, and Help nearby (repairs, installs, garden, errands)' || E'\n' ||
    '🚙 Rides, trips & outings, travel & tickets' || E'\n' ||
    '🎟️ Tickets & coupons' || E'\n' ||
    '🐾 Pets, and pet care while you travel' || E'\n' ||
    '🍲 Home food, fruit & vegetables, meat & dairy' || E'\n' ||
    '🎁 Free stuff, offers & deals' || E'\n' ||
    'And many more on the home page.',

    'How to get the most out of Qetaatak ✨' || E'\n' ||
    '• Post an ad for free in a minute, selling or asking for something' || E'\n' ||
    '• Search once and see people''s ads and big-store prices side by side' || E'\n' ||
    '• "Under 100 / 200 / 500" for cheap finds' || E'\n' ||
    '• Set an alert on anything you are looking for and get notified when it is posted' || E'\n' ||
    '• Chat with sellers without sharing your number' || E'\n' ||
    '• Verify your number on WhatsApp for the "verified" badge' || E'\n' ||
    '• A travel page that compares flights, buses, trains and hotels',

    'We have an offer for you 🎁' || E'\n' ||
    'Just two things:' || E'\n' ||
    '1️⃣ Send your invite link to 3 friends; when they sign up from it, it counts automatically:' || E'\n' ||
    'https://qatatak.web.app/i/' || coalesce(p_code, '') || E'\n' ||
    '   (or they enter your code ' || coalesce(p_code, '') || ' in "Account → Have an invite code?")' || E'\n' ||
    '2️⃣ Post your first ad in any section, selling or asking' || E'\n\n' ||
    'Then we open a free verified store for you and you become a "Qetaatak Partner" for good 🤝' || E'\n' ||
    'When you are done, open "Account → My points & rank" and tap "Claim".',

    'Your points & rank 🏆' || E'\n' ||
    'Everything you do earns points:' || E'\n' ||
    '• Each ad you post: 10 points' || E'\n' ||
    '• Each friend who joins with your code: 50 points' || E'\n' ||
    '• Verifying your number: 20 points' || E'\n' ||
    '• Each review you receive: 5 points' || E'\n\n' ||
    'Ranks & rewards:' || E'\n' ||
    '🥉 Bronze (100): a free featured ad for 3 days' || E'\n' ||
    '🥈 Silver (300): a free store for 1 month' || E'\n' ||
    '🥇 Gold (700): a free store for 3 months' || E'\n' ||
    '💎 Qetaatak Partner (1500): a permanent free store and priority placement' || E'\n\n' ||
    'Follow your points in "Account → My points & rank". Any question? Write to us here any time 💬'
  ];
$$;

create or replace function private.send_welcome(p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
declare p public.profiles; m text; t timestamptz := now(); en boolean;
begin
  select * into p from public.profiles where id = p_user;
  if p.id is null then return; end if;
  if exists (select 1 from public.support_messages where user_id = p_user and kind = 'welcome') then return; end if;
  en := p.locale = 'en';
  foreach m in array case when en then private.welcome_messages_en(p.name, p.invite_code)
                          else private.welcome_messages(p.name, p.invite_code) end loop
    insert into public.support_messages (user_id, from_app, sent_by, body, created_at, kind) values (p_user, true, null, m, t, 'welcome');
    t := t + interval '1 second';
  end loop;
  insert into public.notifications (user_id, title, body, data, group_key)
    values (p_user,
            case when en then 'Welcome to Qetaatak 👋' else 'أهلاً بيك في قطعتك 👋' end,
            case when en then 'We sent you messages with all the sections, features and the free store offer 🎁'
                 else 'بعتنالك رسايل فيها كل الأقسام والمزايا وعرض المتجر المجاني 🎁' end,
            '{"type":"support"}', 'support');
end; $$;

-- Welcome once we know the language: the app reports it (and the country) right after sign-in.
create or replace function private.on_profile_welcome()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  return new;
end; $$;

create or replace function public.touch_last_seen(p_locale text default 'ar')
returns void language plpgsql security definer set search_path = public as $$
declare cc text := public.request_country();
begin
  if cc in ('XX', 'T1') then cc := null; end if;
  update public.profiles
     set last_seen_at = now(),
         locale = case when p_locale in ('ar', 'en') then p_locale else locale end,
         country = coalesce(cc, country)
   where id = auth.uid();
  begin
    perform private.send_welcome(auth.uid());
  exception when others then null;
  end;
end; $$;
revoke execute on function public.touch_last_seen(text) from public, anon;
grant execute on function public.touch_last_seen(text) to authenticated;

-- Accounts made in the last day that never opened the app again still get their welcome (in Arabic).
create or replace function private.welcome_stragglers()
returns void language plpgsql security definer set search_path = public as $$
declare r record;
begin
  for r in select p.id from public.profiles p join auth.users u on u.id = p.id
            where u.created_at between now() - interval '2 days' and now() - interval '30 minutes'
              and not exists (select 1 from public.support_messages s where s.user_id = p.id and s.kind = 'welcome')
  loop
    perform private.send_welcome(r.id);
  end loop;
end; $$;
do $$ begin
  perform cron.unschedule('welcome-stragglers') where exists (select 1 from cron.job where jobname = 'welcome-stragglers');
  perform cron.schedule('welcome-stragglers', '*/30 * * * *', 'select private.welcome_stragglers()');
end $$;

-- ---------- Follow-ups in the user's language ----------
create or replace function private.followups()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0; en boolean;
begin
  for r in select p.id, p.name, p.locale from public.profiles p join auth.users u on u.id = p.id
            where u.created_at between now() - interval '10 days' and now() - interval '3 days'
              and not p.is_banned
              and not exists (select 1 from public.listings l where l.seller_id = p.id)
              and not exists (select 1 from public.support_messages s where s.user_id = p.id and s.kind = 'nudge_post')
            limit 300
  loop
    en := r.locale = 'en';
    perform private.auto_message(r.id, 'nudge_post', case when en then
      'Hi ' || split_part(coalesce(r.name, 'there'), ' ', 1) || ' 👋' || E'\n' ||
      'You have not posted your first ad yet! Got something you do not need? Snap a photo and post it in a minute, free.' || E'\n' ||
      'Or post a "wanted" ad and let sellers come to you 🔎' || E'\n' ||
      'Your first ad brings you closer to the starter mission and a free store 🎁'
    else
      'أهلاً ' || private.first_name(r.name) || ' 👋' || E'\n' ||
      'لسه ما نزّلتش أول إعلان! عندك حاجة مش محتاجها في البيت؟ صوّرها ونزّلها في دقيقة ببلاش.' || E'\n' ||
      'أو لو محتاج حاجة، انزل بوست "مطلوب" وخلّي البيّاعين يوصلولك 🔎' || E'\n' ||
      'وأول إعلان بيقرّبك من مهمة البداية والمتجر المجاني 🎁' end);
    n := n + 1;
  end loop;

  for r in select p.id, p.name, p.locale from public.profiles p
            where p.last_seen_at between now() - interval '60 days' and now() - interval '7 days'
              and not p.is_banned
              and not exists (select 1 from public.support_messages s where s.user_id = p.id and s.kind = 'nudge_back'
                                and s.created_at > now() - interval '30 days')
            limit 300
  loop
    en := r.locale = 'en';
    perform private.auto_message(r.id, 'nudge_back', case when en then
      'We miss you, ' || split_part(coalesce(r.name, 'friend'), ' ', 1) || ' 🙂' || E'\n' ||
      'Lots of new ads since your last visit, and new sections: rides, trips, tickets & coupons, pet care and help nearby.' || E'\n' ||
      'Come and see what is new, and set an alert for anything you are looking for 🔔'
    else
      'وحشتنا يا ' || private.first_name(r.name) || ' 🙂' || E'\n' ||
      'نزل إعلانات جديدة كتير من وقت ما دخلت آخر مرة، وفيه أقسام جديدة: مشاوير وتوصيل، خروجات ورحلات، تذاكر وكوبونات، رعاية الحيوانات، وساعدني في منطقتي.' || E'\n' ||
      'ادخل شوف الجديد، وفعّل تنبيه على أي حاجة بتدور عليها 🔔' end);
    n := n + 1;
  end loop;

  for r in select l.id, l.title, l.seller_id, p.name, p.locale
             from public.listings l join public.profiles p on p.id = l.seller_id
            where l.status = 'active'
              and (select count(*) from public.listing_views v where v.listing_id = l.id) >= 5
              and not exists (select 1 from public.support_messages s where s.user_id = l.seller_id and s.kind = 'views5:' || l.id)
            limit 300
  loop
    en := r.locale = 'en';
    perform private.auto_message(r.seller_id, 'views5:' || r.id, case when en then
      'Good news 👀' || E'\n' || 'Your ad "' || left(r.title, 60) || '" has been viewed 5 times!' || E'\n' ||
      'Tip: clear photos and a fair price get you messages faster. You can also feature the ad to show it at the top ⭐'
    else
      'خبر حلو يا ' || private.first_name(r.name) || ' 👀' || E'\n' ||
      'إعلانك "' || left(r.title, 60) || '" اتشاف 5 مرات!' || E'\n' ||
      'نصيحة: صور واضحة وسعر مناسب بيخلّوا الناس تكلّمك أسرع. وتقدر تميّز الإعلان عشان يظهر فوق ⭐' end);
    n := n + 1;
  end loop;
  return n;
end; $$;

-- ---------- Admin user list: country and language ----------
drop function if exists public.admin_find_users(text);
create or replace function public.admin_find_users(p_query text)
returns table (id uuid, email text, name text, phone text, verified boolean, is_admin boolean,
               is_store boolean, is_banned boolean, created_at timestamptz, listings bigint, trusted boolean,
               city text, last_seen_at timestamptz, phone_verified boolean, invites bigint, invited_by text,
               invite_code text, platform text, locale text, country text)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select p.id, u.email::text, p.name, pp.phone, p.verified,
           exists (select 1 from public.admins a where a.user_id = p.id),
           p.is_store, p.is_banned, u.created_at,
           (select count(*) from public.listings l where l.seller_id = p.id), p.trusted,
           p.city, p.last_seen_at, coalesce(p.phone_verified, false),
           (select count(*) from public.profile_private r where r.referred_by = p.id),
           (select x.name from public.profiles x where x.id = pp.referred_by),
           p.invite_code,
           (select d.platform from public.app_devices d where d.user_id = p.id order by d.last_seen desc limit 1),
           p.locale,
           coalesce(p.country, (select d.country from public.app_devices d where d.user_id = p.id and d.country is not null
                                 order by d.last_seen desc limit 1))
      from public.profiles p
      join auth.users u on u.id = p.id
      left join public.profile_private pp on pp.user_id = p.id
     where coalesce(p_query, '') = ''
        or u.email ilike '%' || p_query || '%'
        or p.name ilike '%' || p_query || '%'
        or pp.phone ilike '%' || p_query || '%'
        or p.invite_code = upper(p_query)
        or p.country = upper(p_query)
     order by u.created_at desc
     limit 300;
end; $$;
revoke all on function public.admin_find_users(text) from public, anon;
grant execute on function public.admin_find_users(text) to authenticated;
