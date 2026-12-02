-- 019: app analytics for the admin dashboard (opens, installs, searches) and a per-user
-- daily limit for online store searches.

-- ---------- 1) Devices and daily activity ----------
-- device_id is a random id the app makes on first start (no personal data).
create table if not exists public.app_devices (
  device_id  text primary key,
  user_id    uuid references public.profiles(id) on delete set null,
  platform   text,
  version    text,
  first_seen timestamptz not null default now(),
  last_seen  timestamptz not null default now()
);
create index if not exists app_devices_first on public.app_devices (first_seen);
alter table public.app_devices enable row level security;

create table if not exists public.app_daily (
  day       date not null default current_date,
  device_id text not null,
  opens     int  not null default 0,
  searches  int  not null default 0,
  primary key (day, device_id)
);
alter table public.app_daily enable row level security;

-- What people search for, per day (for "top searches").
create table if not exists public.search_terms (
  day   date not null default current_date,
  query text not null,
  n     int  not null default 1,
  primary key (day, query)
);
alter table public.search_terms enable row level security;

create or replace function private.clean_device(p text) returns text
language sql immutable as $$ select nullif(left(regexp_replace(coalesce(p, ''), '[^A-Za-z0-9_-]', '', 'g'), 64), '') $$;

-- Called once each time the app starts (also without login).
create or replace function public.track_open(p_device text, p_platform text default null, p_version text default null)
returns void language plpgsql security definer set search_path = public as $$
declare d text := private.clean_device(p_device);
begin
  if d is null then return; end if;
  insert into public.app_devices (device_id, user_id, platform, version)
    values (d, auth.uid(), left(p_platform, 20), left(p_version, 20))
  on conflict (device_id) do update
    set last_seen = now(),
        user_id   = coalesce(auth.uid(), app_devices.user_id),
        platform  = coalesce(excluded.platform, app_devices.platform),
        version   = coalesce(excluded.version, app_devices.version);
  insert into public.app_daily (device_id, opens) values (d, 1)
  on conflict (day, device_id) do update set opens = least(app_daily.opens + 1, 500);
end; $$;

-- Every search in the app (text or category). Replaces track_search for the app.
create or replace function public.log_search(p_device text, p_query text, p_category_id int)
returns void language plpgsql security definer set search_path = public as $$
declare
  d text := private.clean_device(p_device);
  q text := nullif(lower(left(trim(coalesce(p_query, '')), 80)), '');
begin
  if q is null and p_category_id is null then return; end if;
  if d is not null and q is not null then
    insert into public.app_daily (device_id, searches) values (d, 1)
    on conflict (day, device_id) do update set searches = least(app_daily.searches + 1, 1000);
    insert into public.search_terms (query) values (q)
    on conflict (day, query) do update set n = search_terms.n + 1;
  end if;
  if auth.uid() is not null then
    perform public.track_search(p_query, p_category_id);
  end if;
end; $$;

grant execute on function public.track_open(text, text, text) to anon, authenticated;
grant execute on function public.log_search(text, text, int) to anon, authenticated;

-- ---------- 2) Per-user limit for online store searches ----------
-- Used only by the global-search Edge Function (service role). key = user id, or device id.
create table if not exists public.search_quota (
  key  text not null,
  day  date not null default current_date,
  n    int  not null default 0,
  primary key (key, day)
);
alter table public.search_quota enable row level security;

-- Adds one search for key if under p_limit. Returns true when allowed.
create or replace function public.take_search_quota(p_key text, p_limit int)
returns boolean language plpgsql security definer set search_path = public as $$
declare v int;
begin
  insert into public.search_quota (key, n) values (left(p_key, 80), 1)
  on conflict (key, day) do update set n = search_quota.n + 1
    where search_quota.n < p_limit
  returning n into v;
  return v is not null;
end; $$;
revoke execute on function public.take_search_quota(text, int) from public, anon, authenticated;

-- ---------- 3) Admin numbers ----------
create or replace function public.admin_stats()
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return jsonb_build_object(
    'opens_today',      (select coalesce(sum(opens), 0) from public.app_daily where day = current_date),
    'devices_today',    (select count(*) from public.app_daily where day = current_date and opens > 0),
    'installs_today',   (select count(*) from public.app_devices where first_seen >= current_date),
    'installs_7d',      (select count(*) from public.app_devices where first_seen > now() - interval '7 days'),
    'devices_total',    (select count(*) from public.app_devices),
    'searches_today',   (select coalesce(sum(searches), 0) from public.app_daily where day = current_date),
    'searchers_today',  (select count(*) from public.app_daily where day = current_date and searches > 0),
    'online_searches_today', (select count(*) from public.external_search_cache where fetched_at >= current_date),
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

drop function if exists public.admin_daily(int);
create or replace function public.admin_daily(p_days int default 14)
returns table (day date, users bigint, listings bigint, messages bigint, opens bigint, installs bigint, searches bigint)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select d::date,
           (select count(*) from auth.users u where u.created_at::date = d::date),
           (select count(*) from public.listings l where l.created_at::date = d::date),
           (select count(*) from public.messages m where m.created_at::date = d::date),
           (select count(*) from public.app_daily a where a.day = d::date and a.opens > 0),
           (select count(*) from public.app_devices v where v.first_seen::date = d::date),
           (select coalesce(sum(a.searches), 0)::bigint from public.app_daily a where a.day = d::date)
      from generate_series(current_date - (least(p_days, 60) - 1), current_date, interval '1 day') d
     order by 1;
end; $$;

create or replace function public.admin_top_searches(p_days int default 1)
returns table (query text, n bigint)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select t.query, sum(t.n)::bigint
      from public.search_terms t
     where t.day > current_date - greatest(p_days, 1)
     group by t.query
     order by 2 desc
     limit 20;
end; $$;

do $$
declare f text;
begin
  foreach f in array array['admin_daily(int)', 'admin_stats()', 'admin_top_searches(int)']
  loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- Keep 120 days of daily rows.
do $$ begin
  perform cron.unschedule('analytics-cleanup') where exists (select 1 from cron.job where jobname = 'analytics-cleanup');
  perform cron.schedule('analytics-cleanup', '15 3 * * *', $c$
    delete from public.app_daily where day < current_date - 120;
    delete from public.search_terms where day < current_date - 120;
    delete from public.search_quota where day < current_date - 3;
  $c$);
end $$;
