-- Exchange rates, clinics & pharmacies section, free first boost, seller stats, bump packs,
-- offers with accept/decline, weekly jobs post. Safe to rerun.

-- 1) Exchange rates (units per 1 USD; filled with the gold prices).
create table if not exists public.fx_rates (
  code         text primary key,
  per_usd      numeric not null,
  prev_per_usd numeric,
  updated_at   timestamptz not null default now()
);
alter table public.fx_rates enable row level security;
drop policy if exists "fx readable" on public.fx_rates;
create policy "fx readable" on public.fx_rates for select using (true);
revoke all on public.fx_rates from anon, authenticated;
grant select on public.fx_rates to anon, authenticated;
grant all on public.fx_rates to service_role;

-- 2) Clinics & pharmacies: people post their clinic / pharmacy / lab offers; the section page also
--    shows offers found on booking sites, pharmacy chains and labs.
select private.add_category('عيادات وصيدليات',        'Clinics & Pharmacies',      null,                   'clinic',   6);
select private.add_category('عيادات وأطباء',           'Clinics & Doctors',         'Clinics & Pharmacies', 'clinic',   1);
select private.add_category('صيدليات',                 'Pharmacies',                'Clinics & Pharmacies', 'pharmacy', 2);
select private.add_category('معامل تحاليل وأشعة',      'Labs & Radiology',          'Clinics & Pharmacies', 'lab',      3);
select private.add_category('مراكز أسنان وتجميل',      'Dental & Cosmetic Centers', 'Clinics & Pharmacies', 'dental',   4);
select private.add_category('علاج طبيعي وتمريض منزلي', 'Physio & Home Nursing',     'Clinics & Pharmacies', 'nursing',  5);
select private.add_category('عروض وباقات طبية',        'Medical Offers & Packages', 'Clinics & Pharmacies', 'medoffer', 6);

-- 3) A seller's wallet: bump credits and the one free boost (read and changed only through functions).
create table if not exists private.seller_wallet (
  user_id         uuid primary key references public.profiles(id) on delete cascade,
  bump_credits    int not null default 0 check (bump_credits >= 0),
  free_boost_used boolean not null default false,
  updated_at      timestamptz not null default now()
);

-- Free first boost: when a seller has 3 live ads, the third is featured for 3 days (once).
create or replace function private.free_first_boost()
returns trigger language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if new.status <> 'active' or (tg_op = 'UPDATE' and old.status = 'active') then return new; end if;
  if exists (select 1 from private.seller_wallet w where w.user_id = new.seller_id and w.free_boost_used) then return new; end if;
  select count(*) into n from public.listings where seller_id = new.seller_id and status in ('active', 'reserved');
  if n < 3 or (new.featured_until is not null and new.featured_until > now()) then return new; end if;
  insert into private.seller_wallet (user_id, free_boost_used) values (new.seller_id, true)
    on conflict (user_id) do update set free_boost_used = true, updated_at = now();
  update public.listings set featured_until = now() + interval '3 days' where id = new.id;
  perform private.auto_message(new.seller_id, 'free_boost',
    'هدية من قطعتك 🎁' || E'\n' || 'عندك 3 إعلانات دلوقتي، فميّزنا إعلانك «' || new.title || '» ببلاش لمدة 3 أيام ⭐' || E'\n'
    || 'هيظهر فوق في القسم وفي الصفحة الرئيسية. تابع المشاهدات والمكالمات من «إحصائيات الإعلان» في صفحة الإعلان.' || E'\n'
    || 'لو عجبتك النتيجة، تقدر تميّز أي إعلان أو ترفعه لفوق في أي وقت. فريق قطعتك');
  return new;
end; $$;
drop trigger if exists free_first_boost on public.listings;
create trigger free_first_boost after insert or update of status on public.listings
  for each row execute function private.free_first_boost();

-- Sellers who already have 3+ live ads and nothing featured: their newest ad gets the gift now.
do $$
declare r record;
begin
  for r in
    select distinct on (l.seller_id) l.id, l.seller_id, l.title
      from public.listings l
     where l.status = 'active'
       and (select count(*) from public.listings x where x.seller_id = l.seller_id and x.status in ('active', 'reserved')) >= 3
       and not exists (select 1 from public.listings f where f.seller_id = l.seller_id and f.featured_until > now())
       and not exists (select 1 from private.seller_wallet w where w.user_id = l.seller_id and w.free_boost_used)
     order by l.seller_id, l.created_at desc
  loop
    insert into private.seller_wallet (user_id, free_boost_used) values (r.seller_id, true)
      on conflict (user_id) do update set free_boost_used = true, updated_at = now();
    update public.listings set featured_until = now() + interval '3 days' where id = r.id;
    perform private.auto_message(r.seller_id, 'free_boost',
      'هدية من قطعتك 🎁' || E'\n' || 'علشان عندك 3 إعلانات أو أكتر، ميّزنا إعلانك «' || r.title || '» ببلاش لمدة 3 أيام ⭐' || E'\n'
      || 'تابع المشاهدات والمكالمات والرسايل من «إحصائيات الإعلان» في صفحة الإعلان. فريق قطعتك');
  end loop;
end $$;

-- 4) Seller stats: calls, WhatsApp taps, chats and shares per ad per day.
create table if not exists public.listing_contacts (
  listing_id bigint not null references public.listings(id) on delete cascade,
  kind       text not null check (kind in ('call', 'whatsapp', 'chat', 'share')),
  day        date not null default (now() at time zone 'Africa/Cairo')::date,
  n          int not null default 1,
  primary key (listing_id, kind, day)
);
alter table public.listing_contacts enable row level security;
revoke all on public.listing_contacts from anon, authenticated;
grant all on public.listing_contacts to service_role;

create or replace function public.log_contact(p_listing_id bigint, p_kind text)
returns void language plpgsql security definer set search_path = public as $$
declare s uuid;
begin
  if p_kind not in ('call', 'whatsapp', 'chat', 'share') then return; end if;
  select seller_id into s from public.listings where id = p_listing_id;
  if s is null or s = auth.uid() then return; end if;
  if not public.take_rate('contact:' || coalesce(auth.uid()::text, 'anon') || ':' || p_listing_id || ':' || p_kind, 3, 3600) then return; end if;
  insert into public.listing_contacts as c (listing_id, kind) values (p_listing_id, p_kind)
    on conflict (listing_id, kind, day) do update set n = c.n + 1;
end; $$;
revoke all on function public.log_contact(bigint, text) from public;
grant execute on function public.log_contact(bigint, text) to anon, authenticated;

create or replace function public.listing_stats(p_listing_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.listings; w private.seller_wallet; store boolean; wait interval;
begin
  select * into l from public.listings where id = p_listing_id;
  if l.id is null or (l.seller_id is distinct from auth.uid() and not private.is_admin()) then
    raise exception 'not_yours' using errcode = '42501';
  end if;
  select * into w from private.seller_wallet where user_id = l.seller_id;
  select is_store and coalesce(store_until, now()) >= now() into store from public.profiles where id = l.seller_id;
  wait := case when coalesce(store, false) then interval '1 day' else interval '7 days' end;
  return jsonb_build_object(
    'views', l.views,
    'saves', (select count(*) from public.favorites where listing_id = l.id),
    'chats', (select count(*) from public.conversations where listing_id = l.id),
    'calls', (select coalesce(sum(n), 0) from public.listing_contacts where listing_id = l.id and kind = 'call'),
    'whatsapp', (select coalesce(sum(n), 0) from public.listing_contacts where listing_id = l.id and kind = 'whatsapp'),
    'shares', (select coalesce(sum(n), 0) from public.listing_contacts where listing_id = l.id and kind = 'share'),
    'contacts_7d', (select coalesce(sum(n), 0) from public.listing_contacts where listing_id = l.id
                     and day > (now() at time zone 'Africa/Cairo')::date - 7),
    'featured_until', l.featured_until,
    'next_free_bump', greatest(l.bumped_at + wait, now()),
    'bump_credits', coalesce(w.bump_credits, 0),
    'free_boost_used', coalesce(w.free_boost_used, false));
end; $$;
revoke all on function public.listing_stats(bigint) from public, anon;
grant execute on function public.listing_stats(bigint) to authenticated;

-- 5) Bump packs: 5 extra "move to top" for 30 EGP. A paid bump works any time (no 7-day wait).
create or replace function public.bump_listing(p_listing_id bigint)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare
  l public.listings;
  store boolean;
  wait interval;
  credits int;
begin
  if auth.uid() is null then
    raise exception 'permission denied' using errcode = '42501';
  end if;
  select * into l from public.listings where id = p_listing_id;
  if l.id is null or l.seller_id is distinct from auth.uid() then
    raise exception 'not_yours' using errcode = '42501';
  end if;
  if l.status not in ('active', 'reserved') then raise exception 'not_active'; end if;
  select is_store and coalesce(store_until, now()) >= now() into store from public.profiles where id = auth.uid();
  wait := case when coalesce(store, false) then interval '1 day' else interval '7 days' end;
  if l.bumped_at > now() - wait then
    update private.seller_wallet set bump_credits = bump_credits - 1, updated_at = now()
     where user_id = auth.uid() and bump_credits > 0
     returning bump_credits into credits;
    if credits is null then
      raise exception 'bump_wait:%', to_char(l.bumped_at + wait, 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
    end if;
  end if;
  update public.listings set bumped_at = now() where id = p_listing_id;
  return now() + wait;
end; $$;
revoke all on function public.bump_listing(bigint) from public, anon;
grant execute on function public.bump_listing(bigint) to authenticated;

create table if not exists public.bump_requests (
  id         bigserial primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  pack       int not null default 5,
  price      int not null default 30,
  status     text not null default 'pending' check (status in ('pending', 'done', 'rejected')),
  created_at timestamptz not null default now()
);
alter table public.bump_requests enable row level security;
revoke all on public.bump_requests from anon, authenticated;
grant all on public.bump_requests to service_role;

create or replace function public.request_bump_pack()
returns void language plpgsql security definer set search_path = public as $$
declare rid bigint;
begin
  if auth.uid() is null then raise exception 'permission denied' using errcode = '42501'; end if;
  if exists (select 1 from public.bump_requests where user_id = auth.uid() and status = 'pending' and created_at > now() - interval '1 day') then
    return;
  end if;
  insert into public.bump_requests (user_id) values (auth.uid()) returning id into rid;
  perform private.auto_message(auth.uid(), 'bump_request',
    'وصلنا طلب باقة الرفع ⬆️' || E'\n' || '5 مرات رفع لفوق في أي وقت — السعر 30 ج' || E'\n\n'
    || 'الدفع فودافون كاش أو إنستاباي: رد هنا أو كلّمنا واتساب 01099967350 ونبعتلك رقم التحويل.' || E'\n'
    || 'بعد التحويل ابعت صورة الإيصال هنا 📷 والرصيد هيتضاف على طول.' || E'\n' || 'فريق قطعتك');
  perform private.call_notify(jsonb_build_object('type', 'bump_request', 'request_id', rid));
end; $$;
revoke all on function public.request_bump_pack() from public, anon;
grant execute on function public.request_bump_pack() to authenticated;

create or replace function public.admin_grant_bumps(p_user uuid, p_n int)
returns int language plpgsql security definer set search_path = public as $$
declare total int;
begin
  perform private.assert_admin();
  if p_n is null or p_n <= 0 or p_n > 100 then raise exception 'bad_amount'; end if;
  insert into private.seller_wallet (user_id, bump_credits) values (p_user, p_n)
    on conflict (user_id) do update set bump_credits = private.seller_wallet.bump_credits + p_n, updated_at = now()
    returning bump_credits into total;
  update public.bump_requests set status = 'done' where user_id = p_user and status = 'pending';
  perform private.auto_message(p_user, 'bump_on',
    'تم ✅ اتضافلك ' || p_n || ' مرات رفع — رصيدك دلوقتي ' || total || '.' || E'\n'
    || 'من صفحة إعلانك اختار «ارفع لفوق» في أي وقت والإعلان يطلع أول القسم. فريق قطعتك');
  return total;
end; $$;
revoke all on function public.admin_grant_bumps(uuid, int) from public, anon;
grant execute on function public.admin_grant_bumps(uuid, int) to authenticated;

-- 6) Offers in chat: the buyer offers a price; the seller accepts or declines.
alter table public.messages add column if not exists offer_price numeric;
alter table public.messages add column if not exists offer_status text;
alter table public.messages drop constraint if exists messages_offer_status_check;
alter table public.messages add constraint messages_offer_status_check
  check (offer_status is null or offer_status in ('pending', 'accepted', 'declined'));
grant select (offer_price, offer_status) on public.messages to authenticated;

create or replace function public.make_offer(p_conversation_id bigint, p_price numeric, p_body text)
returns bigint language plpgsql security definer set search_path = public as $$
declare c public.conversations; mid bigint;
begin
  select * into c from public.conversations where id = p_conversation_id;
  if c.id is null or c.buyer_id is distinct from auth.uid() then raise exception 'not_yours' using errcode = '42501'; end if;
  if p_price is null or p_price <= 0 or p_price > 1e10 then raise exception 'bad_price'; end if;
  -- An older pending offer in this chat is replaced by the new one.
  update public.messages set offer_status = 'declined'
   where conversation_id = c.id and sender_id = auth.uid() and offer_status = 'pending';
  insert into public.messages (conversation_id, sender_id, body, offer_price, offer_status)
  values (c.id, auth.uid(), left(p_body, 2000), p_price, 'pending') returning id into mid;
  return mid;
end; $$;
revoke all on function public.make_offer(bigint, numeric, text) from public, anon;
grant execute on function public.make_offer(bigint, numeric, text) to authenticated;

create or replace function public.respond_offer(p_message_id bigint, p_accept boolean, p_body text)
returns void language plpgsql security definer set search_path = public as $$
declare m public.messages; c public.conversations;
begin
  select * into m from public.messages where id = p_message_id;
  select * into c from public.conversations where id = m.conversation_id;
  if m.id is null or c.seller_id is distinct from auth.uid() or m.sender_id <> c.buyer_id then
    raise exception 'not_yours' using errcode = '42501';
  end if;
  if m.offer_status is distinct from 'pending' then raise exception 'offer_closed'; end if;
  update public.messages set offer_status = case when p_accept then 'accepted' else 'declined' end where id = m.id;
  insert into public.messages (conversation_id, sender_id, body) values (c.id, auth.uid(), left(p_body, 2000));
end; $$;
revoke all on function public.respond_offer(bigint, boolean, text) from public, anon;
grant execute on function public.respond_offer(bigint, boolean, text) to authenticated;

-- 7) Weekly jobs post on the Telegram channel (Saturday 9:00 Cairo). The Friday email now carries jobs too.
do $$
begin
  perform cron.unschedule('weekly-jobs-post') where exists (select 1 from cron.job where jobname = 'weekly-jobs-post');
  perform cron.schedule('weekly-jobs-post', '0 7 * * 6', $c$select private.call_notify_long('{"type":"weekly_jobs_post"}'::jsonb)$c$);
end $$;

select json_build_object(
  'fx_table', to_regclass('public.fx_rates') is not null,
  'clinics', (select count(*) from public.categories c where c.name_en = 'Clinics & Pharmacies'
               or c.parent_id = (select id from public.categories where name_en = 'Clinics & Pharmacies' and parent_id is null limit 1)),
  'free_boosts', (select count(*) from private.seller_wallet where free_boost_used),
  'featured_now', (select count(*) from public.listings where featured_until > now()),
  'offer_cols', (select count(*) from information_schema.columns where table_name = 'messages' and column_name in ('offer_price', 'offer_status')),
  'jobs_cron', (select count(*) from cron.job where jobname = 'weekly-jobs-post'));
