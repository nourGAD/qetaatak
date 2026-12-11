-- 040: real numbers on the admin dashboard.
-- * "Today" is the Cairo day (was UTC, so it reset at 2am Cairo time).
-- * Android app and website are counted apart (the website and our own test robots were counted as "installs").
-- * Where a website visitor came from (utm_source / Facebook click), to follow ad campaigns.
alter table public.app_devices add column if not exists source text;

create or replace function private.cairo_today() returns date
language sql stable as $$ select (now() at time zone 'Africa/Cairo')::date $$;

drop function if exists public.track_open(text, text, text);
create or replace function public.track_open(p_device text, p_platform text default null, p_version text default null,
                                             p_source text default null)
returns void language plpgsql security definer set search_path = public as $$
declare d text := private.clean_device(p_device);
begin
  if d is null then return; end if;
  insert into public.app_devices (device_id, user_id, platform, version, source)
    values (d, auth.uid(), left(p_platform, 20), left(p_version, 20), nullif(left(lower(p_source), 40), ''))
  on conflict (device_id) do update
    set last_seen = now(),
        user_id   = coalesce(auth.uid(), app_devices.user_id),
        platform  = coalesce(excluded.platform, app_devices.platform),
        version   = coalesce(excluded.version, app_devices.version),
        source    = coalesce(app_devices.source, excluded.source);
  insert into public.app_daily (day, device_id, opens) values (private.cairo_today(), d, 1)
  on conflict (day, device_id) do update set opens = least(app_daily.opens + 1, 500);
end; $$;
grant execute on function public.track_open(text, text, text, text) to anon, authenticated;

create or replace function public.log_search(p_device text, p_query text, p_category_id int)
returns void language plpgsql security definer set search_path = public as $$
declare
  d text := private.clean_device(p_device);
  q text := nullif(lower(left(trim(coalesce(p_query, '')), 80)), '');
begin
  if q is null and p_category_id is null then return; end if;
  if d is not null and q is not null then
    insert into public.app_daily (day, device_id, searches) values (private.cairo_today(), d, 1)
    on conflict (day, device_id) do update set searches = least(app_daily.searches + 1, 1000);
    insert into public.search_terms (query) values (q)
    on conflict (day, query) do update set n = search_terms.n + 1;
  end if;
  if auth.uid() is not null then
    perform public.track_search(p_query, p_category_id);
  end if;
end; $$;
grant execute on function public.log_search(text, text, int) to anon, authenticated;

create or replace function public.admin_stats()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  today date := private.cairo_today();
  t0 timestamptz := (today::timestamp at time zone 'Africa/Cairo');
begin
  perform private.assert_admin();
  return jsonb_build_object(
    -- Android app (compare with Play Console)
    'devices_today',    (select count(*) from public.app_daily a join public.app_devices d using (device_id)
                          where a.day = today and a.opens > 0 and d.platform = 'android'),
    'opens_today',      (select coalesce(sum(a.opens), 0) from public.app_daily a join public.app_devices d using (device_id)
                          where a.day = today and d.platform = 'android'),
    'installs_today',   (select count(*) from public.app_devices where platform = 'android' and first_seen >= t0),
    'installs_7d',      (select count(*) from public.app_devices where platform = 'android' and first_seen > now() - interval '7 days'),
    'android_active_30d', (select count(*) from public.app_devices where platform = 'android' and last_seen > now() - interval '30 days'),
    'devices_total',    (select count(*) from public.app_devices where platform = 'android'),
    -- Website
    'web_today',        (select count(*) from public.app_daily a join public.app_devices d using (device_id)
                          where a.day = today and a.opens > 0 and d.platform = 'web'),
    'web_new_7d',       (select count(*) from public.app_devices where platform = 'web' and first_seen > now() - interval '7 days'),
    'web_facebook_7d',  (select count(*) from public.app_devices where platform = 'web' and source like 'f%b%'
                          and first_seen > now() - interval '7 days'),
    -- Searches
    'searches_today',   (select coalesce(sum(searches), 0) from public.app_daily where day = today),
    'searchers_today',  (select count(*) from public.app_daily where day = today and searches > 0),
    'online_searches_today', (select count(*) from public.external_search_cache where fetched_at >= t0),
    -- Accounts and ads
    'users',            (select count(*) from auth.users),
    'new_users_7d',     (select count(*) from auth.users where created_at > now() - interval '7 days'),
    'active_today',     (select count(*) from public.profiles where last_seen_at >= t0),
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
revoke all on function public.admin_stats() from public, anon;
grant execute on function public.admin_stats() to authenticated;
