-- Per-person limits the admin can raise, a fuller user view for the admin, and messages that bring
-- sellers back: first ad featured free, "put your first ad", a weekly report, a nudge for quiet ads,
-- "sold?" after two weeks, and a warning in chat when someone asks for money up front. Safe to rerun.

-- 1) Per-person limits (empty = the normal limit).
create table if not exists public.user_limits (
  user_id          uuid primary key references public.profiles(id) on delete cascade,
  phone_per_day    int check (phone_per_day between 0 and 10000),
  voice_per_day    int check (voice_per_day between 0 and 1000),
  searches_per_day int check (searches_per_day between 0 and 10000),
  imports_per_day  int check (imports_per_day between 0 and 10000),
  bulk_rows        int check (bulk_rows between 0 and 5000),
  note             text,
  updated_at       timestamptz not null default now(),
  updated_by       uuid
);
alter table public.user_limits enable row level security;
revoke all on public.user_limits from anon, authenticated;
grant all on public.user_limits to service_role;

create or replace function private.user_limit(p_user uuid, p_key text, p_default int)
returns int language sql stable security definer set search_path = public as $$
  select coalesce((select case p_key
                            when 'phone' then phone_per_day
                            when 'voice' then voice_per_day
                            when 'searches' then searches_per_day
                            when 'imports' then imports_per_day
                            when 'bulk' then bulk_rows end
                     from public.user_limits where user_id = p_user), p_default);
$$;

-- My own limits (the app shows "x left today").
create or replace function public.my_limits()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'phone', private.user_limit(auth.uid(), 'phone', 40),
    'voice', private.user_limit(auth.uid(), 'voice', 2),
    'searches', private.user_limit(auth.uid(), 'searches', 10),
    'imports', private.user_limit(auth.uid(), 'imports', 10),
    'bulk', private.user_limit(auth.uid(), 'bulk', 50));
$$;
grant execute on function public.my_limits() to authenticated;

create or replace function public.admin_set_limits(p_user uuid, p_phone int, p_voice int, p_searches int,
                                                   p_imports int, p_bulk int, p_note text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  insert into public.user_limits (user_id, phone_per_day, voice_per_day, searches_per_day, imports_per_day, bulk_rows, note, updated_at, updated_by)
  values (p_user, p_phone, p_voice, p_searches, p_imports, p_bulk, nullif(trim(p_note), ''), now(), auth.uid())
  on conflict (user_id) do update set phone_per_day = excluded.phone_per_day, voice_per_day = excluded.voice_per_day,
    searches_per_day = excluded.searches_per_day, imports_per_day = excluded.imports_per_day, bulk_rows = excluded.bulk_rows,
    note = excluded.note, updated_at = now(), updated_by = auth.uid();
end; $$;
revoke all on function public.admin_set_limits(uuid, int, int, int, int, int, text) from public, anon;
grant execute on function public.admin_set_limits(uuid, int, int, int, int, int, text) to authenticated;

-- Everything about one person in one call, for the admin.
create or replace function public.admin_user_overview(p_user uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb;
begin
  perform private.assert_admin();
  select jsonb_build_object(
    'listings_active', (select count(*) from public.listings where seller_id = p_user and status in ('active', 'reserved')),
    'listings_sold', (select count(*) from public.listings where seller_id = p_user and status = 'sold'),
    'listings_all', (select count(*) from public.listings where seller_id = p_user),
    'views', (select coalesce(sum(views), 0) from public.listings where seller_id = p_user),
    'chats', (select count(*) from public.conversations where buyer_id = p_user or seller_id = p_user),
    'messages_7d', (select count(*) from public.messages where sender_id = p_user and created_at > now() - interval '7 days'),
    'calls', (select count(*) from public.calls where caller_id = p_user or callee_id = p_user),
    'reports_against', (select count(*) from public.reports rp join public.listings l on l.id = rp.listing_id where l.seller_id = p_user),
    'phone_reveals_today', (select count(*) from public.phone_reveals where viewer = p_user and day = current_date),
    'devices', (select coalesce(jsonb_agg(jsonb_build_object('platform', platform, 'country', country, 'last_seen', last_seen)
                                          order by last_seen desc nulls last), '[]'::jsonb)
                  from (select * from public.app_devices where user_id = p_user order by last_seen desc nulls last limit 5) d),
    'push', (select count(*) from public.device_tokens where user_id = p_user) + (select count(*) from public.voip_tokens where user_id = p_user),
    'limits', (select to_jsonb(x) - 'user_id' from public.user_limits x where x.user_id = p_user),
    'defaults', jsonb_build_object('phone', 40, 'voice', 2, 'searches', 10, 'imports', 10, 'bulk', 50),
    'recent', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'title', title, 'price', price, 'status', status,
                                                            'views', views, 'at', created_at) order by created_at desc), '[]'::jsonb)
                 from (select * from public.listings where seller_id = p_user order by created_at desc limit 8) l)
  ) into r;
  return r;
end; $$;
revoke all on function public.admin_user_overview(uuid) from public, anon;
grant execute on function public.admin_user_overview(uuid) to authenticated;

-- Limits used where they apply.
create or replace function private.media_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare who uuid := coalesce(auth.uid(), new.sender_id);
begin
  if new.audio_url is not null then
    if new.audio_url !~ ('^chat/' || new.conversation_id || '/') then raise exception 'bad_media'; end if;
    if not private.is_admin() and private.voice_used(who) >= private.user_limit(who, 'voice', 2) then raise exception 'voice_limit'; end if;
    new.audio_ms := least(greatest(coalesce(new.audio_ms, 0), 0), 120000);
  end if;
  if new.image_url is not null and new.image_url !~ '^https://' and new.image_url !~ ('^chat/' || new.conversation_id || '/') then
    raise exception 'bad_media';
  end if;
  if new.video_url is not null and new.video_url !~ ('^chat/' || new.conversation_id || '/') then
    raise exception 'bad_media';
  end if;
  return new;
end $$;

create or replace function public.voice_left()
returns int language sql stable security definer set search_path = public as $$
  select case when auth.uid() is null then 0
              when private.is_admin() then 99
              else greatest(0, private.user_limit(auth.uid(), 'voice', 2) - private.voice_used(auth.uid())) end;
$$;

create or replace function public.seller_phone(p_user uuid, p_listing int default null)
returns text language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  if p_user = auth.uid() then return (select phone from public.profile_private where user_id = p_user); end if;
  if p_listing is not null and exists (select 1 from public.listings where id = p_listing and seller_id = p_user and hide_phone) then
    return null;
  end if;
  if coalesce((select is_banned from public.profiles where id = auth.uid()), false) then raise exception 'banned'; end if;
  if not exists (select 1 from public.phone_reveals where viewer = auth.uid() and target = p_user and day = current_date) then
    select count(*) into n from public.phone_reveals where viewer = auth.uid() and day = current_date;
    if n >= private.user_limit(auth.uid(), 'phone', 40) and not private.is_admin() then raise exception 'phone_limit'; end if;
    insert into public.phone_reveals (viewer, target) values (auth.uid(), p_user) on conflict do nothing;
  end if;
  return (select phone from public.profile_private where user_id = p_user);
end; $$;

-- 2) The FIRST ad of every seller is featured free for 3 days (was: the third).
create or replace function private.free_first_boost()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status <> 'active' or (tg_op = 'UPDATE' and old.status = 'active') then return new; end if;
  if exists (select 1 from private.seller_wallet w where w.user_id = new.seller_id and w.free_boost_used) then return new; end if;
  if new.featured_until is not null and new.featured_until > now() then return new; end if;
  insert into private.seller_wallet (user_id, free_boost_used) values (new.seller_id, true)
    on conflict (user_id) do update set free_boost_used = true, updated_at = now();
  update public.listings set featured_until = now() + interval '3 days' where id = new.id;
  perform private.auto_message(new.seller_id, 'free_boost',
    'هدية من قطعتك 🎁' || E'\n' || 'ميّزنا إعلانك «' || new.title || '» ببلاش لمدة 3 أيام ⭐' || E'\n'
    || 'هيظهر فوق في القسم وفي الصفحة الرئيسية. تابع المشاهدات والمكالمات من «إحصائيات الإعلان» في صفحة الإعلان. فريق قطعتك');
  return new;
end; $$;

-- 3) Messages that bring people back. Each one is sent once per person / ad.
create table if not exists private.nudges (
  kind  text not null,
  ref   text not null,
  at    timestamptz not null default now(),
  primary key (kind, ref)
);

-- Signed up a day ago or more, never put an ad.
create or replace function private.nudge_first_listing()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  for r in
    select p.id, private.first_name(p.name) as fname
      from public.profiles p join auth.users u on u.id = p.id
     where u.created_at < now() - interval '1 day' and u.created_at > now() - interval '90 days'
       and coalesce(p.is_banned, false) = false
       and not exists (select 1 from public.listings l where l.seller_id = p.id)
       and not exists (select 1 from private.nudges x where x.kind = 'first_listing' and x.ref = p.id::text)
     order by u.created_at desc limit 300
  loop
    insert into private.nudges (kind, ref) values ('first_listing', r.id::text) on conflict do nothing;
    perform private.auto_message(r.id, 'first_listing',
      'أهلاً ' || r.fname || ' 👋' || E'\n' || 'عندك حاجة مش محتاجها؟ حط أول إعلان ليك النهارده في دقيقة 📸' || E'\n'
      || '🎁 أول إعلان بنميّزهولك ببلاش 3 أيام، فيظهر فوق في القسم وفي الصفحة الرئيسية.' || E'\n'
      || '✨ صوّر المنتج والذكاء الاصطناعي يكتبلك العنوان والوصف والسعر.' || E'\n'
      || 'ادخل «أضف إعلان» من الزرار اللي تحت. فريق قطعتك');
    n := n + 1;
  end loop;
  return n;
end; $$;

-- Weekly, for every seller with live ads: how the week went.
create or replace function private.weekly_seller_report()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0; wk text := to_char(now() at time zone 'Africa/Cairo', 'IYYY-IW');
begin
  for r in
    select l.seller_id, private.first_name(p.name) as fname,
           count(*) as ads, coalesce(sum(l.views), 0) as views,
           (select count(*) from public.conversations c join public.listings x on x.id = c.listing_id
             where x.seller_id = l.seller_id and c.created_at > now() - interval '7 days') as chats,
           (select coalesce(sum(k.n), 0) from public.listing_contacts k join public.listings x on x.id = k.listing_id
             where x.seller_id = l.seller_id and k.day > current_date - 7) as contacts,
           (select count(*) from public.favorites f join public.listings x on x.id = f.listing_id
             where x.seller_id = l.seller_id) as saves
      from public.listings l join public.profiles p on p.id = l.seller_id
     where l.status in ('active', 'reserved') and coalesce(p.is_banned, false) = false
     group by l.seller_id, p.name
  loop
    continue when exists (select 1 from private.nudges x where x.kind = 'weekly_' || wk and x.ref = r.seller_id::text);
    insert into private.nudges (kind, ref) values ('weekly_' || wk, r.seller_id::text) on conflict do nothing;
    perform private.auto_message(r.seller_id, 'weekly_report',
      'تقرير الأسبوع 📊 يا ' || r.fname || E'\n'
      || '📦 إعلاناتك الشغالة: ' || r.ads || E'\n'
      || '👀 المشاهدات: ' || r.views || E'\n'
      || '💬 محادثات جديدة الأسبوع ده: ' || r.chats || E'\n'
      || '📞 تواصل (اتصال/واتساب/مشاركة): ' || r.contacts || E'\n'
      || '❤️ حفظوا إعلاناتك: ' || r.saves || E'\n'
      || case when r.chats + r.contacts = 0
              then 'نصيحة: صور أوضح وسعر أقرب للسوق بيجيبوا ناس أكتر. وتقدر ترفع إعلانك لأول القايمة ببلاش من صفحة الإعلان.'
              else 'برافو 👏 رد على الرسايل بسرعة علشان تبيع أسرع.' end
      || E'\n' || 'فريق قطعتك');
    n := n + 1;
  end loop;
  return n;
end; $$;

-- Quiet ads (10+ days, nobody wrote or called in 10 days) and "sold?" at two weeks.
create or replace function private.nudge_listings()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  -- "Sold?" two weeks after posting.
  for r in
    select l.id, l.seller_id, l.title from public.listings l
     where l.status in ('active', 'reserved') and l.created_at < now() - interval '14 days' and l.created_at > now() - interval '60 days'
       and not exists (select 1 from private.nudges x where x.kind = 'sold_q' and x.ref = l.id::text)
     limit 300
  loop
    insert into private.nudges (kind, ref) values ('sold_q', r.id::text) on conflict do nothing;
    perform private.auto_message(r.seller_id, 'sold_question',
      'إعلانك «' || r.title || '» بقاله أسبوعين 🗓️' || E'\n'
      || '✅ لو اتباع: افتح الإعلان وعلّم عليه «اتباع»، علشان الناس ماتكلمكش عليه تاني.' || E'\n'
      || '🔄 لو لسه: ارفعه لأول القايمة ببلاش من صفحة الإعلان، أو نزّل السعر شوية. فريق قطعتك');
    n := n + 1;
  end loop;
  -- Quiet for 10 days.
  for r in
    select l.id, l.seller_id, l.title from public.listings l
     where l.status = 'active' and l.created_at < now() - interval '10 days'
       and not exists (select 1 from public.conversations c where c.listing_id = l.id and c.created_at > now() - interval '10 days')
       and not exists (select 1 from public.listing_contacts k where k.listing_id = l.id and k.day > current_date - 10)
       and not exists (select 1 from private.nudges x where x.kind = 'quiet' and x.ref = l.id::text)
     limit 300
  loop
    insert into private.nudges (kind, ref) values ('quiet', r.id::text) on conflict do nothing;
    perform private.auto_message(r.seller_id, 'quiet_listing',
      'محدش كلمك على «' || r.title || '» من فترة 🤔 جرّب حاجة من دول:' || E'\n'
      || '📸 صور أوضح في نور النهار ومن كذا زاوية' || E'\n'
      || '💰 سعر أقرب للسوق (شوف «السعر المقترح» وانت بتعدّل الإعلان)' || E'\n'
      || '⬆️ ارفعه لأول القايمة ببلاش من صفحة الإعلان' || E'\n' || 'فريق قطعتك');
    n := n + 1;
  end loop;
  return n;
end; $$;

-- 4) Someone asks for money / a code up front in chat: warn the other person once per conversation.
create or replace function private.chat_scam_warning()
returns trigger language plpgsql security definer set search_path = public as $$
declare other uuid;
begin
  if new.body is null or new.body !~* '(فودافون ?كاش|اورانج ?كاش|اتصالات ?كاش|we ?pay|انستا ?باي|instapay|vodafone ?cash|عربون|حو[ّ]?ل(لي|ي)? (ال)?(فلوس|مبلغ|مقدم|عربون)|ابعت(لي)? (ال)?كود|كود (التفعيل|التحقق|الواتس)|رقم (الفيزا|الكارت))' then
    return new;
  end if;
  if exists (select 1 from private.nudges where kind = 'scam_warn' and ref = new.conversation_id::text) then return new; end if;
  select case when c.buyer_id = new.sender_id then c.seller_id else c.buyer_id end into other
    from public.conversations c where c.id = new.conversation_id;
  if other is null then return new; end if;
  insert into private.nudges (kind, ref) values ('scam_warn', new.conversation_id::text) on conflict do nothing;
  perform private.auto_message(other, 'scam_warning',
    '⚠️ تنبيه أمان من قطعتك' || E'\n'
    || 'في محادثة عندك اتطلب فيها فلوس مقدم أو كود. ماتحوّلش فلوس ولا عربون قبل ما تشوف الحاجة بعينك، '
    || 'وماتديش أي كود يجيلك في رسالة لحد أبداً. قابل البايع في مكان عام واستلم وادفع في نفس الوقت.' || E'\n'
    || 'لو حاسس إنه نصاب، بلّغ عن الإعلان من صفحته. فريق قطعتك');
  return new;
end; $$;
drop trigger if exists chat_scam_warning on public.messages;
create trigger chat_scam_warning after insert on public.messages
  for each row execute function private.chat_scam_warning();

-- 5) Schedules (Cairo time ≈ UTC+2).
select cron.unschedule(jobname) from cron.job where jobname in ('nudge-first-listing', 'weekly-seller-report', 'nudge-listings');
select cron.schedule('nudge-first-listing', '0 16 * * *', 'select private.nudge_first_listing()');   -- 6 pm daily
select cron.schedule('weekly-seller-report', '0 9 * * 5', 'select private.weekly_seller_report()'); -- Friday 11 am
select cron.schedule('nudge-listings', '0 15 * * *', 'select private.nudge_listings()');           -- 5 pm daily

select json_build_object(
  'limits_table', to_regclass('public.user_limits') is not null,
  'jobs', (select count(*) from cron.job where jobname in ('nudge-first-listing', 'weekly-seller-report', 'nudge-listings')));
