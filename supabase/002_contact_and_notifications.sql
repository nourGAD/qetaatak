-- =====================================================================
-- قطعتك / Qetaatak — migration 002
--   1) Seller phone numbers visible to logged-in users only
--   2) Activity tracking + email preferences
--   3) Saved searches ("notify me when it's posted")
--   4) Email triggers: welcome, new-listing match, inactivity reminder
-- Run AFTER schema.sql, once, in: Supabase → SQL Editor → New query
-- =====================================================================

create schema if not exists private;

-- ---------- 1) Profiles: new columns + column-level privacy -------------

alter table public.profiles add column if not exists last_seen_at     timestamptz not null default now();
alter table public.profiles add column if not exists last_reminded_at timestamptz;
alter table public.profiles add column if not exists email_opt_out    boolean not null default false;
alter table public.profiles add column if not exists locale           text not null default 'ar';

-- Visitors (not logged in) can see a seller's name and city, but NOT the phone.
revoke select on public.profiles from anon;
grant  select (id, name, city, avatar_url, created_at) on public.profiles to anon;

-- Logged-in users can see phones; activity columns stay private.
revoke select on public.profiles from authenticated;
grant  select (id, name, phone, city, avatar_url, created_at, email_opt_out, locale)
  on public.profiles to authenticated;

-- Users may only edit these columns of their own row (RLS limits the row).
revoke update on public.profiles from anon, authenticated;
grant  update (name, phone, city, avatar_url, email_opt_out) on public.profiles to authenticated;

-- Called by the app on launch: marks the user active and stores their language.
create or replace function public.touch_last_seen(p_locale text default 'ar')
returns void language sql security definer set search_path = public as $$
  update public.profiles
     set last_seen_at = now(),
         locale = case when p_locale in ('ar', 'en') then p_locale else locale end
   where id = auth.uid();
$$;
revoke execute on function public.touch_last_seen(text) from public, anon;
grant  execute on function public.touch_last_seen(text) to authenticated;

-- ---------- 2) Saved searches -----------------------------------------

create table if not exists public.saved_searches (
  id           bigserial primary key,
  user_id      uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  query        text,
  category_id  int references public.categories(id) on delete cascade,
  make_id      int references public.car_makes(id) on delete cascade,
  model_id     int references public.car_models(id) on delete cascade,
  year         int,
  condition    text check (condition in ('new', 'used')),
  governorate  text,
  max_price    numeric(12,2),
  created_at   timestamptz not null default now()
);
create index if not exists saved_searches_user_idx on public.saved_searches (user_id);

alter table public.saved_searches enable row level security;
create policy "saved searches own" on public.saved_searches for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------- 3) Functions used by the email Edge Function -------------
-- (service_role only — the app can't call these)

-- Everyone whose saved search matches a newly posted listing (one row per user).
create or replace function public.matching_searches(p_listing_id bigint)
returns table (user_id uuid, email text, name text, locale text)
language sql security definer set search_path = public as $$
  select distinct on (s.user_id) s.user_id, u.email::text, p.name, p.locale
  from public.listings l
  join public.saved_searches s on s.user_id <> l.seller_id
  join public.profiles p on p.id = s.user_id and not p.email_opt_out
  join auth.users u on u.id = s.user_id
  where l.id = p_listing_id
    and l.status = 'active'
    and (s.category_id is null or s.category_id = l.category_id)
    and (s.make_id     is null or s.make_id     = l.make_id)
    and (s.model_id    is null or s.model_id    = l.model_id)
    and (s.condition   is null or s.condition   = l.condition)
    and (s.governorate is null or s.governorate = l.governorate)
    and (s.max_price   is null or l.price <= s.max_price)
    and (s.year        is null or (l.year_from <= s.year and l.year_to >= s.year))
    and (s.query is null or s.query = ''
         or l.title ilike '%' || s.query || '%'
         or coalesce(l.description, '') ilike '%' || s.query || '%')
  order by s.user_id;
$$;

-- Users who haven't opened the app for p_days and haven't been reminded since.
create or replace function public.inactive_users(p_days int, p_limit int default 250)
returns table (user_id uuid, email text, name text, locale text)
language sql security definer set search_path = public as $$
  select p.id, u.email::text, p.name, p.locale
  from public.profiles p
  join auth.users u on u.id = p.id
  where p.last_seen_at < now() - make_interval(days => p_days)
    and not p.email_opt_out
    and u.email is not null
    and (p.last_reminded_at is null or p.last_reminded_at < p.last_seen_at)
  limit p_limit;
$$;

revoke execute on function public.matching_searches(bigint) from public, anon, authenticated;
revoke execute on function public.inactive_users(int, int)  from public, anon, authenticated;
grant  execute on function public.matching_searches(bigint) to service_role;
grant  execute on function public.inactive_users(int, int)  to service_role;

-- ---------- 4) Calling the Edge Function from the database ----------

create extension if not exists pg_net with schema extensions;

-- Reads the project URL + shared secret from Vault (see README step "Emails").
create or replace function private.call_notify(payload jsonb)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  v_url    text;
  v_secret text;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_secret';
  if v_url is null or v_secret is null then
    return; -- emails not configured yet: do nothing
  end if;
  perform net.http_post(
    url     := v_url || '/functions/v1/notify',
    body    := payload,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret)
  );
end; $$;

create or replace function private.on_profile_created()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform private.call_notify(jsonb_build_object('type', 'welcome', 'user_id', new.id));
  return new;
end; $$;

create or replace function private.on_listing_created()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform private.call_notify(jsonb_build_object('type', 'new_listing', 'listing_id', new.id));
  return new;
end; $$;

drop trigger if exists send_welcome_email on public.profiles;
create trigger send_welcome_email
  after insert on public.profiles
  for each row execute function private.on_profile_created();

drop trigger if exists notify_saved_searches on public.listings;
create trigger notify_saved_searches
  after insert on public.listings
  for each row execute function private.on_listing_created();

-- ---------- 5) Daily inactivity reminder (18:00 Cairo = 16:00 UTC) ----

create extension if not exists pg_cron with schema pg_catalog;

select cron.schedule(
  'qetaatak-inactive-reminders',
  '0 16 * * *',
  $$ select private.call_notify('{"type": "inactive"}'::jsonb) $$
);
