-- =====================================================================
-- قطعتك — migration 007
--   1) Extra listing details (area/district + real-estate / car fields)
--   2) Seller reviews (stars + comment) with average on the profile
--   3) Block users + report users (chat safety)
--   4) Push notification device tokens + push on new chat messages
--   5) Store packages (merchant subscription) + free listing limit
--   6) Admins: is_admin flag + admin functions used by the in-app admin screen
-- Safe to run more than once.
-- =====================================================================

-- ---------- 1) Listing details ---------------------------------------

alter table public.listings add column if not exists area  text;                      -- district / neighbourhood
alter table public.listings add column if not exists attrs jsonb not null default '{}'; -- e.g. {"rooms":3,"area_m2":120}
create index if not exists listings_attrs_idx on public.listings using gin (attrs);
grant insert (area, attrs) on public.listings to authenticated;
grant update (area, attrs) on public.listings to authenticated;

-- ---------- 2) Profiles: new public columns --------------------------

alter table public.profiles add column if not exists is_admin     boolean not null default false;
alter table public.profiles add column if not exists rating_avg   numeric(3,2);
alter table public.profiles add column if not exists rating_count int not null default 0;
alter table public.profiles add column if not exists is_store     boolean not null default false;
alter table public.profiles add column if not exists store_name   text;
alter table public.profiles add column if not exists store_bio    text;
alter table public.profiles add column if not exists store_until  timestamptz;
grant select (is_admin, rating_avg, rating_count, is_store, store_name, store_bio, store_until)
  on public.profiles to anon, authenticated;
grant update (store_name, store_bio) on public.profiles to authenticated;

-- ---------- 3) Seller reviews ---------------------------------------

create table if not exists public.seller_reviews (
  id           bigserial primary key,
  seller_id    uuid not null references public.profiles(id) on delete cascade,
  reviewer_id  uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  rating       int  not null check (rating between 1 and 5),
  comment      text check (char_length(comment) <= 500),
  created_at   timestamptz not null default now(),
  unique (seller_id, reviewer_id),
  check (seller_id <> reviewer_id)
);
create index if not exists seller_reviews_seller_idx on public.seller_reviews (seller_id, created_at desc);
alter table public.seller_reviews enable row level security;

drop policy if exists "reviews readable" on public.seller_reviews;
create policy "reviews readable" on public.seller_reviews for select using (true);
-- Only someone who chatted with the seller about a listing can review them.
drop policy if exists "reviews insert after chat" on public.seller_reviews;
create policy "reviews insert after chat" on public.seller_reviews for insert
  with check (reviewer_id = auth.uid()
              and exists (select 1 from public.conversations c
                          where c.buyer_id = auth.uid() and c.seller_id = seller_reviews.seller_id));
drop policy if exists "reviews update own" on public.seller_reviews;
create policy "reviews update own" on public.seller_reviews for update
  using (reviewer_id = auth.uid()) with check (reviewer_id = auth.uid());
drop policy if exists "reviews delete own" on public.seller_reviews;
create policy "reviews delete own" on public.seller_reviews for delete using (reviewer_id = auth.uid());

create or replace function private.refresh_seller_rating()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  sid uuid := coalesce(new.seller_id, old.seller_id);
begin
  update public.profiles p
     set rating_avg   = (select round(avg(rating)::numeric, 2) from public.seller_reviews where seller_id = sid),
         rating_count = (select count(*) from public.seller_reviews where seller_id = sid)
   where p.id = sid;
  return null;
end; $$;
drop trigger if exists seller_rating_refresh on public.seller_reviews;
create trigger seller_rating_refresh
  after insert or update or delete on public.seller_reviews
  for each row execute function private.refresh_seller_rating();

-- ---------- 4) Blocks + user reports ---------------------------------

create table if not exists public.user_blocks (
  blocker_id  uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  blocked_id  uuid not null references public.profiles(id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (blocker_id, blocked_id)
);
alter table public.user_blocks enable row level security;
drop policy if exists "blocks own" on public.user_blocks;
create policy "blocks own" on public.user_blocks for all
  using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());

-- A blocked user can no longer send messages to the person who blocked them.
drop policy if exists "messages participants send" on public.messages;
create policy "messages participants send" on public.messages for insert
  with check (
    sender_id = auth.uid()
    and exists (select 1 from public.conversations c
                where c.id = conversation_id and auth.uid() in (c.buyer_id, c.seller_id))
    and not exists (
      select 1 from public.conversations c
      join public.user_blocks b
        on b.blocked_id = auth.uid()
       and b.blocker_id = case when c.buyer_id = auth.uid() then c.seller_id else c.buyer_id end
      where c.id = conversation_id)
  );

create table if not exists public.user_reports (
  id           bigserial primary key,
  reporter_id  uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  reported_id  uuid not null references public.profiles(id) on delete cascade,
  reason       text,
  created_at   timestamptz not null default now()
);
alter table public.user_reports enable row level security;
drop policy if exists "user reports insert own" on public.user_reports;
create policy "user reports insert own" on public.user_reports for insert
  with check (reporter_id = auth.uid() and reported_id <> auth.uid());

-- ---------- 5) Push notification tokens ------------------------------

create table if not exists public.device_tokens (
  token       text primary key,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  platform    text,
  updated_at  timestamptz not null default now()
);
create index if not exists device_tokens_user_idx on public.device_tokens (user_id);
alter table public.device_tokens enable row level security; -- written only through register_device()

create or replace function public.register_device(p_token text, p_platform text default 'android')
returns void language sql security definer set search_path = public as $$
  insert into public.device_tokens (token, user_id, platform, updated_at)
  values (p_token, auth.uid(), p_platform, now())
  on conflict (token) do update set user_id = auth.uid(), platform = excluded.platform, updated_at = now();
$$;
create or replace function public.unregister_device(p_token text)
returns void language sql security definer set search_path = public as $$
  delete from public.device_tokens where token = p_token and user_id = auth.uid();
$$;
revoke execute on function public.register_device(text, text) from public, anon;
revoke execute on function public.unregister_device(text) from public, anon;
grant execute on function public.register_device(text, text) to authenticated;
grant execute on function public.unregister_device(text) to authenticated;

create or replace function private.on_message_created()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform private.call_notify(jsonb_build_object('type', 'new_message', 'message_id', new.id));
  return new;
end; $$;
drop trigger if exists push_new_message on public.messages;
create trigger push_new_message
  after insert on public.messages
  for each row execute function private.on_message_created();

-- ---------- 6) Store packages ---------------------------------------

create table if not exists public.store_requests (
  id          bigserial primary key,
  user_id     uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  store_name  text not null check (char_length(store_name) between 2 and 60),
  months      int not null check (months in (1, 3, 12)),
  status      text not null default 'pending' check (status in ('pending', 'active', 'rejected')),
  created_at  timestamptz not null default now()
);
alter table public.store_requests enable row level security;
drop policy if exists "store requests own insert" on public.store_requests;
create policy "store requests own insert" on public.store_requests for insert with check (user_id = auth.uid());
drop policy if exists "store requests own read" on public.store_requests;
create policy "store requests own read" on public.store_requests for select using (user_id = auth.uid());

create or replace function private.on_store_request()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform private.call_notify(jsonb_build_object('type', 'store_request', 'request_id', new.id));
  return new;
end; $$;
drop trigger if exists notify_store_request on public.store_requests;
create trigger notify_store_request
  after insert on public.store_requests
  for each row execute function private.on_store_request();

-- Free accounts can have up to 20 active listings; stores are unlimited.
create or replace function private.check_listing_limit()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  is_active_store boolean;
  active_count int;
begin
  select (p.is_store and coalesce(p.store_until, now()) >= now()) or p.is_admin
    into is_active_store from public.profiles p where p.id = new.seller_id;
  if coalesce(is_active_store, false) then return new; end if;
  select count(*) into active_count from public.listings where seller_id = new.seller_id and status = 'active';
  if active_count >= 20 then
    raise exception 'listing_limit' using hint = 'Free accounts can have 20 active listings';
  end if;
  return new;
end; $$;
drop trigger if exists listing_limit on public.listings;
create trigger listing_limit
  before insert on public.listings
  for each row execute function private.check_listing_limit();

-- ---------- 7) Admins -----------------------------------------------

create or replace function private.assert_admin()
returns void language plpgsql security definer set search_path = public as $$
begin
  if not coalesce((select is_admin from public.profiles where id = auth.uid()), false) then
    raise exception 'not_admin';
  end if;
end; $$;

create or replace function public.admin_stats()
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return jsonb_build_object(
    'users',            (select count(*) from auth.users),
    'new_users_7d',     (select count(*) from auth.users where created_at > now() - interval '7 days'),
    'active_today',     (select count(*) from public.profiles where last_seen_at > now() - interval '1 day'),
    'active_7d',        (select count(*) from public.profiles where last_seen_at > now() - interval '7 days'),
    'listings_active',  (select count(*) from public.listings where status = 'active'),
    'listings_sold',    (select count(*) from public.listings where status = 'sold'),
    'featured_now',     (select count(*) from public.listings where featured_until > now()),
    'stores',           (select count(*) from public.profiles where is_store and coalesce(store_until, now()) >= now()),
    'pending_featured', (select count(*) from public.feature_requests where status = 'pending'),
    'pending_stores',   (select count(*) from public.store_requests where status = 'pending'),
    'listing_reports',  (select count(*) from public.reports),
    'user_reports',     (select count(*) from public.user_reports),
    'alerts',           (select count(*) from public.saved_searches),
    'messages_7d',      (select count(*) from public.messages where created_at > now() - interval '7 days')
  );
end; $$;

create or replace function public.admin_requests()
returns table (kind text, id bigint, status text, created_at timestamptz, detail text, extra int,
               user_id uuid, user_name text, user_email text, user_phone text, listing_id bigint)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select 'featured'::text, f.id, f.status, f.created_at, l.title, f.days, f.user_id, p.name, u.email::text, p.phone, f.listing_id
      from public.feature_requests f
      join public.listings l on l.id = f.listing_id
      join public.profiles p on p.id = f.user_id
      join auth.users u on u.id = f.user_id
    union all
    select 'store'::text, s.id, s.status, s.created_at, s.store_name, s.months, s.user_id, p.name, u.email::text, p.phone, null::bigint
      from public.store_requests s
      join public.profiles p on p.id = s.user_id
      join auth.users u on u.id = s.user_id
    order by 4 desc
    limit 200;
end; $$;

create or replace function public.admin_activate(p_kind text, p_id bigint)
returns text language plpgsql security definer set search_path = public as $$
declare
  r public.store_requests;
begin
  perform private.assert_admin();
  if p_kind = 'featured' then
    return private.activate_feature(p_id);
  elsif p_kind = 'store' then
    select * into r from public.store_requests where id = p_id;
    if r.id is null then return 'not found'; end if;
    update public.profiles
       set is_store = true, verified = true, store_name = r.store_name,
           store_until = greatest(coalesce(store_until, now()), now()) + make_interval(months => r.months)
     where id = r.user_id;
    update public.store_requests set status = 'active' where id = p_id;
    return 'store activated';
  end if;
  return 'unknown kind';
end; $$;

create or replace function public.admin_reject(p_kind text, p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  if p_kind = 'featured' then
    update public.feature_requests set status = 'rejected' where id = p_id;
  elsif p_kind = 'store' then
    update public.store_requests set status = 'rejected' where id = p_id;
  end if;
end; $$;

create or replace function public.admin_reports()
returns table (kind text, id bigint, created_at timestamptz, reason text, target_id text, target_name text,
               reporter_email text)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select 'listing'::text, r.id, r.created_at, r.reason, r.listing_id::text, l.title, u.email::text
      from public.reports r
      join public.listings l on l.id = r.listing_id
      join auth.users u on u.id = r.reporter_id
    union all
    select 'user'::text, r.id, r.created_at, r.reason, r.reported_id::text, coalesce(p.name, ''), u.email::text
      from public.user_reports r
      join public.profiles p on p.id = r.reported_id
      join auth.users u on u.id = r.reporter_id
    order by 3 desc
    limit 200;
end; $$;

create or replace function public.admin_dismiss_report(p_kind text, p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  if p_kind = 'listing' then delete from public.reports where id = p_id;
  else delete from public.user_reports where id = p_id; end if;
end; $$;

create or replace function public.admin_delete_listing(p_listing_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  delete from public.listings where id = p_listing_id;
end; $$;

create or replace function public.admin_find_users(p_query text)
returns table (id uuid, email text, name text, phone text, verified boolean, is_admin boolean,
               is_store boolean, created_at timestamptz, listings bigint)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select p.id, u.email::text, p.name, p.phone, p.verified, p.is_admin, p.is_store, u.created_at,
           (select count(*) from public.listings l where l.seller_id = p.id)
      from public.profiles p
      join auth.users u on u.id = p.id
     where coalesce(p_query, '') = ''
        or u.email ilike '%' || p_query || '%'
        or p.name ilike '%' || p_query || '%'
        or p.phone ilike '%' || p_query || '%'
     order by u.created_at desc
     limit 50;
end; $$;

create or replace function public.admin_set_flag(p_user uuid, p_flag text, p_value boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  if p_flag = 'verified' then
    update public.profiles set verified = p_value where id = p_user;
  elsif p_flag = 'is_admin' then
    if p_user = auth.uid() and not p_value then raise exception 'cannot_remove_self'; end if;
    update public.profiles set is_admin = p_value where id = p_user;
  elsif p_flag = 'is_store' then
    update public.profiles set is_store = p_value,
           store_until = case when p_value then coalesce(store_until, now() + interval '1 month') else store_until end
     where id = p_user;
  else
    raise exception 'unknown_flag';
  end if;
end; $$;

do $$
declare f text;
begin
  foreach f in array array[
    'admin_stats()', 'admin_requests()', 'admin_activate(text, bigint)', 'admin_reject(text, bigint)',
    'admin_reports()', 'admin_dismiss_report(text, bigint)', 'admin_delete_listing(bigint)',
    'admin_find_users(text)', 'admin_set_flag(uuid, text, boolean)']
  loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- The first admin: the app owner.
update public.profiles set is_admin = true
 where id in (select id from auth.users where email = 'nour0gad@gmail.com');
