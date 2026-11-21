-- =====================================================================
-- قطعتك — migration 009
--   1) Listing status: active / reserved / sold / removed (by admin, with a reason)
--      + old price (discounts) + "negotiable"
--   2) Admin: remove a listing with a reason (seller is told), feature a listing,
--      ban users, daily numbers, top categories, all-listings search
--   3) What people look at / search for → daily suggestion notification
--   4) Seller reply rate (seller page)
--   5) Jobs from job sites (cache)
-- Safe to run more than once.
-- =====================================================================

-- ---------- 1) Listing status + prices --------------------------------

alter table public.listings drop constraint if exists listings_status_check;
alter table public.listings add constraint listings_status_check
  check (status in ('active', 'reserved', 'sold', 'removed'));
alter table public.listings add column if not exists old_price      numeric(12,2) check (old_price is null or old_price >= 0);
alter table public.listings add column if not exists negotiable     boolean not null default false;
alter table public.listings add column if not exists removed_reason text;
alter table public.listings add column if not exists removed_at     timestamptz;
grant insert (old_price, negotiable) on public.listings to authenticated;
grant update (old_price, negotiable) on public.listings to authenticated;

-- Removed listings: only the seller (to see why) and admins can open them.
drop policy if exists "listings readable" on public.listings;
create policy "listings readable" on public.listings for select
  using (status <> 'removed' or seller_id = auth.uid()
         or coalesce((select is_admin from public.profiles where id = auth.uid()), false));

-- Sellers can't remove/restore listings themselves (only admins can), and banned users can't post.
create or replace function private.guard_listing_status()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  admin boolean := coalesce((select is_admin from public.profiles where id = auth.uid()), false);
begin
  if auth.uid() is null or admin then return new; end if; -- server jobs + admins
  if tg_op = 'INSERT' then
    if coalesce((select is_banned from public.profiles where id = new.seller_id), false) then
      raise exception 'banned';
    end if;
    if new.status = 'removed' then new.status := 'active'; end if;
  elsif old.status = 'removed' or new.status = 'removed' then
    raise exception 'listing_removed';
  end if;
  return new;
end; $$;

-- ---------- 2) Bans ---------------------------------------------------

alter table public.profiles add column if not exists is_banned boolean not null default false;
grant select (is_banned) on public.profiles to authenticated;

drop trigger if exists listing_status_guard on public.listings;
create trigger listing_status_guard
  before insert or update on public.listings
  for each row execute function private.guard_listing_status();

-- Banned users can't send messages.
create or replace function private.guard_banned_sender()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if coalesce((select is_banned from public.profiles where id = new.sender_id), false) then
    raise exception 'banned';
  end if;
  return new;
end; $$;
drop trigger if exists messages_banned_guard on public.messages;
create trigger messages_banned_guard
  before insert on public.messages
  for each row execute function private.guard_banned_sender();

-- ---------- 3) Interests + daily suggestions --------------------------

alter table public.profiles add column if not exists daily_tips     boolean not null default true;
alter table public.profiles add column if not exists last_tip_at    timestamptz;
grant select (daily_tips) on public.profiles to authenticated;
grant update (daily_tips) on public.profiles to authenticated;

create table if not exists public.listing_views (
  user_id     uuid not null references public.profiles(id) on delete cascade,
  listing_id  bigint not null references public.listings(id) on delete cascade,
  category_id int,
  viewed_at   timestamptz not null default now(),
  primary key (user_id, listing_id)
);
create index if not exists listing_views_recent on public.listing_views (user_id, viewed_at desc);
alter table public.listing_views enable row level security; -- written only through the function below

create table if not exists public.user_searches (
  id          bigserial primary key,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  query       text,
  category_id int,
  created_at  timestamptz not null default now()
);
create index if not exists user_searches_recent on public.user_searches (user_id, created_at desc);
alter table public.user_searches enable row level security;

-- Also counts views (for "views" on the listing).
alter table public.listings add column if not exists views int not null default 0;

create or replace function public.track_view(p_listing_id bigint)
returns void language plpgsql security definer set search_path = public as $$
declare cat int; seller uuid;
begin
  select category_id, seller_id into cat, seller from public.listings where id = p_listing_id;
  if seller is null then return; end if;
  if auth.uid() is distinct from seller then
    update public.listings set views = views + 1 where id = p_listing_id;
  end if;
  if auth.uid() is not null and auth.uid() <> seller then
    insert into public.listing_views (user_id, listing_id, category_id) values (auth.uid(), p_listing_id, cat)
      on conflict (user_id, listing_id) do update set viewed_at = now();
  end if;
end; $$;
grant execute on function public.track_view(bigint) to anon, authenticated;

create or replace function public.track_search(p_query text, p_category_id int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or (coalesce(trim(p_query), '') = '' and p_category_id is null) then return; end if;
  insert into public.user_searches (user_id, query, category_id)
    values (auth.uid(), nullif(left(trim(p_query), 80), ''), p_category_id);
  delete from public.user_searches where user_id = auth.uid()
    and id not in (select id from public.user_searches where user_id = auth.uid() order by created_at desc limit 50);
end; $$;
grant execute on function public.track_search(text, int) to authenticated;

-- One suggestion per user (who has the app with notifications and didn't get one in 20h).
-- kind: 'listing' (a new listing in a category they looked at), 'search' (their last search),
--       'featured' (a featured listing), 'ask' (just "what are you looking for today?").
create or replace function public.daily_picks()
returns table (user_id uuid, locale text, kind text, listing_id bigint, title text, query text, category_id int)
language sql security definer set search_path = public as $$
  with users as (
    select p.id, coalesce(p.locale, 'ar') as locale
      from public.profiles p
     where p.daily_tips and not p.is_banned
       and exists (select 1 from public.device_tokens d where d.user_id = p.id)
       and (p.last_tip_at is null or p.last_tip_at < now() - interval '20 hours')
  ),
  fav_cat as (  -- the category each user looked at most in the last 2 weeks
    select distinct on (v.user_id) v.user_id, v.category_id
      from public.listing_views v
     where v.viewed_at > now() - interval '14 days' and v.category_id is not null
     group by v.user_id, v.category_id
     order by v.user_id, count(*) desc
  ),
  new_in_cat as (
    select distinct on (f.user_id) f.user_id, l.id, l.title, l.category_id
      from fav_cat f
      join public.listings l on l.category_id = f.category_id
     where l.status = 'active' and l.seller_id <> f.user_id
       and l.created_at > now() - interval '3 days'
       and not exists (select 1 from public.listing_views v where v.user_id = f.user_id and v.listing_id = l.id)
     order by f.user_id, (l.featured_until > now()) desc nulls last, l.created_at desc
  ),
  last_search as (
    select distinct on (s.user_id) s.user_id, s.query, s.category_id
      from public.user_searches s
     where s.created_at > now() - interval '14 days'
     order by s.user_id, s.created_at desc
  ),
  featured as (
    select l.id, l.title, l.category_id from public.listings l
     where l.status = 'active' and l.featured_until > now()
     order by random() limit 1
  )
  select u.id, u.locale,
         case when n.id is not null then 'listing'
              when s.user_id is not null then 'search'
              when fe.id is not null then 'featured'
              else 'ask' end,
         coalesce(n.id, case when s.user_id is null then fe.id end),
         coalesce(n.title, case when s.user_id is null then fe.title end),
         s.query,
         coalesce(n.category_id, s.category_id)
    from users u
    left join new_in_cat n on n.user_id = u.id
    left join last_search s on s.user_id = u.id
    left join featured fe on true;
$$;
revoke execute on function public.daily_picks() from public, anon, authenticated;
grant execute on function public.daily_picks() to service_role;

create or replace function public.mark_tipped(p_users uuid[])
returns void language sql security definer set search_path = public as $$
  update public.profiles set last_tip_at = now() where id = any(p_users);
$$;
revoke execute on function public.mark_tipped(uuid[]) from public, anon, authenticated;
grant execute on function public.mark_tipped(uuid[]) to service_role;

-- Every day at 19:00 Cairo time (17:00 UTC).
do $$
begin
  perform cron.unschedule('qetaatak-daily-tips') where exists (select 1 from cron.job where jobname = 'qetaatak-daily-tips');
  perform cron.schedule('qetaatak-daily-tips', '0 17 * * *',
    $c$ select private.call_notify('{"type": "daily_tips"}'::jsonb) $c$);
end $$;

-- ---------- 4) Seller reply rate --------------------------------------

-- Of the chats buyers started in the last 90 days, how many the seller answered, and how fast.
create or replace function public.seller_stats(p_seller uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  with convs as (
    select c.id,
           (select min(m.created_at) from public.messages m where m.conversation_id = c.id and m.sender_id <> p_seller) as asked,
           (select min(m.created_at) from public.messages m where m.conversation_id = c.id and m.sender_id = p_seller) as answered
      from public.conversations c
     where c.seller_id = p_seller and c.created_at > now() - interval '90 days'
  )
  select jsonb_build_object(
    'chats',       count(*) filter (where asked is not null),
    'reply_rate',  case when count(*) filter (where asked is not null) = 0 then null
                        else round(100.0 * count(*) filter (where asked is not null and answered is not null)
                                   / count(*) filter (where asked is not null)) end,
    'reply_minutes', round(extract(epoch from percentile_cont(0.5) within group (order by answered - asked)
                                   filter (where answered > asked)) / 60),
    'sold',        (select count(*) from public.listings where seller_id = p_seller and status = 'sold')
  ) from convs;
$$;
grant execute on function public.seller_stats(uuid) to anon, authenticated;

-- ---------- 5) Admin tools --------------------------------------------

alter table public.reports add column if not exists handled boolean not null default false;

-- Removes a listing (hidden from everyone) and tells the seller why (push + email).
create or replace function public.admin_remove_listing(p_listing_id bigint, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  update public.listings
     set status = 'removed', removed_reason = nullif(trim(p_reason), ''), removed_at = now(), featured_until = null
   where id = p_listing_id;
  delete from public.reports where listing_id = p_listing_id;
  perform private.call_notify(jsonb_build_object('type', 'listing_removed', 'listing_id', p_listing_id));
end; $$;

create or replace function public.admin_restore_listing(p_listing_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  update public.listings set status = 'active', removed_reason = null, removed_at = null where id = p_listing_id;
end; $$;

-- Feature a listing for N days for free (0 = stop featuring).
create or replace function public.admin_feature_listing(p_listing_id bigint, p_days int)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  update public.listings
     set featured_until = case when p_days <= 0 then null
                               else greatest(coalesce(featured_until, now()), now()) + make_interval(days => p_days) end
   where id = p_listing_id;
end; $$;

-- Numbers per day for the last N days (chart on the admin screen).
create or replace function public.admin_daily(p_days int default 14)
returns table (day date, users bigint, listings bigint, messages bigint)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select d::date,
           (select count(*) from auth.users u where u.created_at::date = d::date),
           (select count(*) from public.listings l where l.created_at::date = d::date),
           (select count(*) from public.messages m where m.created_at::date = d::date)
      from generate_series(current_date - (least(p_days, 60) - 1), current_date, interval '1 day') d
     order by 1;
end; $$;

create or replace function public.admin_top_categories()
returns table (category_id int, name_ar text, name_en text, listings bigint, views bigint)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select c.id, c.name_ar, c.name_en, count(l.id), coalesce(sum(l.views), 0)::bigint
      from public.listings l
      join public.categories c on c.id = coalesce(
             (select x.id from public.categories x where x.id = l.category_id and x.parent_id is null),
             (select p.id from public.categories x join public.categories p on p.id = x.parent_id
               where x.id = l.category_id and p.parent_id is null),
             (select g.id from public.categories x join public.categories p on p.id = x.parent_id
                join public.categories g on g.id = p.parent_id where x.id = l.category_id))
     where l.status in ('active', 'reserved')
     group by c.id
     order by 4 desc
     limit 10;
end; $$;

-- All listings, newest first, with search and status filter.
create or replace function public.admin_listings(p_query text, p_status text)
returns table (id bigint, title text, price numeric, status text, created_at timestamptz, views int,
               featured_until timestamptz, seller_id uuid, seller_name text, seller_email text,
               image text, removed_reason text, reports bigint)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select l.id, l.title, l.price, l.status, l.created_at, l.views, l.featured_until, l.seller_id,
           p.name, u.email::text,
           (select i.url from public.listing_images i where i.listing_id = l.id order by i.sort_order limit 1),
           l.removed_reason,
           (select count(*) from public.reports r where r.listing_id = l.id)
      from public.listings l
      join public.profiles p on p.id = l.seller_id
      join auth.users u on u.id = l.seller_id
     where (coalesce(p_status, '') = '' or l.status = p_status
            or (p_status = 'featured' and l.featured_until > now()))
       and (coalesce(p_query, '') = '' or l.title ilike '%' || p_query || '%'
            or u.email ilike '%' || p_query || '%' or l.id::text = p_query)
     order by l.created_at desc
     limit 100;
end; $$;

-- Users list now also shows bans.
drop function if exists public.admin_find_users(text);
create or replace function public.admin_find_users(p_query text)
returns table (id uuid, email text, name text, phone text, verified boolean, is_admin boolean,
               is_store boolean, is_banned boolean, created_at timestamptz, listings bigint)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select p.id, u.email::text, p.name, p.phone, p.verified, p.is_admin, p.is_store, p.is_banned, u.created_at,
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
  elsif p_flag = 'is_banned' then
    if p_user = auth.uid() then raise exception 'cannot_ban_self'; end if;
    update public.profiles set is_banned = p_value where id = p_user;
  else
    raise exception 'unknown_flag';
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
    'listings_active',  (select count(*) from public.listings where status in ('active', 'reserved')),
    'new_listings_7d',  (select count(*) from public.listings where created_at > now() - interval '7 days'),
    'listings_sold',    (select count(*) from public.listings where status = 'sold'),
    'listings_removed', (select count(*) from public.listings where status = 'removed'),
    'featured_now',     (select count(*) from public.listings where featured_until > now()),
    'stores',           (select count(*) from public.profiles where is_store and coalesce(store_until, now()) >= now()),
    'pending_featured', (select count(*) from public.feature_requests where status = 'pending'),
    'pending_stores',   (select count(*) from public.store_requests where status = 'pending'),
    'listing_reports',  (select count(*) from public.reports),
    'user_reports',     (select count(*) from public.user_reports),
    'alerts',           (select count(*) from public.saved_searches),
    'messages_7d',      (select count(*) from public.messages where created_at > now() - interval '7 days'),
    'views_7d',         (select count(*) from public.listing_views where viewed_at > now() - interval '7 days'),
    'push_devices',     (select count(*) from public.device_tokens),
    'banned',           (select count(*) from public.profiles where is_banned)
  );
end; $$;

do $$
declare f text;
begin
  foreach f in array array[
    'admin_remove_listing(bigint, text)', 'admin_restore_listing(bigint)', 'admin_feature_listing(bigint, int)',
    'admin_daily(int)', 'admin_top_categories()', 'admin_listings(text, text)', 'admin_find_users(text)',
    'admin_set_flag(uuid, text, boolean)', 'admin_stats()']
  loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ---------- 6) Jobs from job sites (filled by the global-search function) ----

create table if not exists public.external_jobs (
  id          bigserial primary key,
  url         text not null unique,
  title       text not null,
  company     text,
  location    text,
  via         text,
  posted      text,
  job_type    text,
  logo        text,
  query       text,
  updated_at  timestamptz not null default now()
);
create index if not exists external_jobs_recent on public.external_jobs (updated_at desc);
alter table public.external_jobs enable row level security;
drop policy if exists "jobs readable" on public.external_jobs;
create policy "jobs readable" on public.external_jobs for select using (true);
grant select on public.external_jobs to anon, authenticated;

-- ---------- 7) Store results: drop old non-product pages (category pages had no photo) ----

delete from public.external_products
 where (source = 'Dubizzle (OLX)' and product_url !~ '/ad/')
    or (source = 'noon' and product_url !~ '/p/');
delete from public.external_search_cache;

select 'ok' as migration_009;
