-- 022: security fixes after a user report, plus review of new sellers' ads.
--  1. Nobody can see who is an admin, banned, their settings or other people's phone numbers in bulk.
--     Phones move to a private table; the app asks for one seller's phone at a time (limited per day).
--  2. Uploads: images only, max 6 MB.
--  3. Ads of new (not trusted) sellers wait for an admin's approval; after 3 approved ads
--     (or when an admin marks them trusted) they publish directly.

-- ---------- helpers ----------
create or replace function private.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select is_admin from public.profiles where id = auth.uid()), false)
$$;
grant usage on schema private to anon, authenticated;
grant execute on function private.is_admin() to anon, authenticated;

-- Policies that read profiles.is_admin directly would break once that column is hidden.
drop policy if exists "listings readable" on public.listings;
drop policy if exists "banners readable" on public.banners;
drop policy if exists "banners admin" on public.banners;
create policy "banners readable" on public.banners for select
  using ((active and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now())) or private.is_admin());
create policy "banners admin" on public.banners for all using (private.is_admin()) with check (private.is_admin());
drop policy if exists "coupons readable" on public.coupons;
drop policy if exists "coupons admin" on public.coupons;
create policy "coupons readable" on public.coupons for select
  using ((active and (expires_at is null or expires_at > now())) or private.is_admin());
create policy "coupons admin" on public.coupons for all using (private.is_admin()) with check (private.is_admin());
drop policy if exists "daily pushes admin" on public.daily_pushes;
create policy "daily pushes admin" on public.daily_pushes for all using (private.is_admin()) with check (private.is_admin());
drop policy if exists "banner images upload" on storage.objects;
create policy "banner images upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'listing-images' and (storage.foldername(name))[1] = 'banners' and private.is_admin());

-- ---------- 1) private phone ----------
create table if not exists public.profile_private (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  phone   text
);
alter table public.profile_private enable row level security; -- no policies: only through functions
revoke all on public.profile_private from anon, authenticated;

insert into public.profile_private (user_id, phone)
  select id, phone from public.profiles where phone is not null and phone <> ''
on conflict (user_id) do update set phone = excluded.phone;
update public.profiles set phone = null where phone is not null;

-- Older app versions still write profiles.phone: keep it there for no one, store it privately.
create or replace function private.stash_phone()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.phone is not null then
    insert into public.profile_private (user_id, phone) values (new.id, nullif(trim(new.phone), ''))
    on conflict (user_id) do update set phone = excluded.phone;
    new.phone := null;
  end if;
  return new;
end; $$;
-- (new users: profile_private needs the profile row first, so that case runs after insert, below)
drop trigger if exists profiles_stash_phone on public.profiles;
create trigger profiles_stash_phone before update of phone on public.profiles
  for each row execute function private.stash_phone();
create or replace function private.stash_phone_new()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.phone is not null then
    insert into public.profile_private (user_id, phone) values (new.id, nullif(trim(new.phone), ''))
    on conflict (user_id) do update set phone = excluded.phone;
    update public.profiles set phone = null where id = new.id;
  end if;
  return null;
end; $$;
drop trigger if exists profiles_stash_phone_new on public.profiles;
create trigger profiles_stash_phone_new after insert on public.profiles
  for each row execute function private.stash_phone_new();

-- Column access: visitors and users see only public profile columns.
revoke select, insert, update on public.profiles from anon, authenticated;
grant select (id, name, city, avatar_url, created_at, verified, is_store, store_name, store_bio, store_until,
              rating_avg, rating_count, followers) on public.profiles to anon, authenticated;
grant select (phone) on public.profiles to authenticated; -- always empty now; older app versions ask for it
grant update (name, phone, city, avatar_url, email_opt_out, daily_tips, store_name, store_bio)
  on public.profiles to authenticated;

-- The logged-in user's own private settings.
create or replace function public.my_account()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p public.profiles;
begin
  if auth.uid() is null then return null; end if;
  select * into p from public.profiles where id = auth.uid();
  return jsonb_build_object(
    'phone', (select phone from public.profile_private where user_id = auth.uid()),
    'email_opt_out', p.email_opt_out,
    'daily_tips', p.daily_tips,
    'locale', p.locale,
    'is_admin', p.is_admin,
    'is_banned', p.is_banned,
    'trusted', p.trusted
  );
end; $$;

-- One seller's phone, for a logged-in user (max 40 different people a day, against scraping).
create table if not exists public.phone_reveals (
  viewer uuid not null,
  target uuid not null,
  day    date not null default current_date,
  primary key (viewer, target, day)
);
alter table public.phone_reveals enable row level security;
revoke all on public.phone_reveals from anon, authenticated;

create or replace function public.seller_phone(p_user uuid)
returns text language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  if p_user = auth.uid() then return (select phone from public.profile_private where user_id = p_user); end if;
  if coalesce((select is_banned from public.profiles where id = auth.uid()), false) then raise exception 'banned'; end if;
  if not exists (select 1 from public.phone_reveals where viewer = auth.uid() and target = p_user and day = current_date) then
    select count(*) into n from public.phone_reveals where viewer = auth.uid() and day = current_date;
    if n >= 40 and not private.is_admin() then raise exception 'phone_limit'; end if;
    insert into public.phone_reveals (viewer, target) values (auth.uid(), p_user) on conflict do nothing;
  end if;
  return (select phone from public.profile_private where user_id = p_user);
end; $$;

create or replace function public.set_my_phone(p_phone text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'login'; end if;
  insert into public.profile_private (user_id, phone) values (auth.uid(), nullif(trim(left(p_phone, 30)), ''))
  on conflict (user_id) do update set phone = excluded.phone;
end; $$;

revoke execute on function public.my_account() from public, anon;
revoke execute on function public.seller_phone(uuid) from public, anon;
revoke execute on function public.set_my_phone(text) from public, anon;
grant execute on function public.my_account() to authenticated;
grant execute on function public.seller_phone(uuid) to authenticated;
grant execute on function public.set_my_phone(text) to authenticated;

-- Admin lists read the private phone.
create or replace function public.admin_requests()
returns table (kind text, id bigint, status text, created_at timestamptz, detail text, extra int,
               user_id uuid, user_name text, user_email text, user_phone text, listing_id bigint)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select 'featured'::text, f.id, f.status, f.created_at, l.title, f.days, f.user_id, p.name, u.email::text, pp.phone, f.listing_id
      from public.feature_requests f
      join public.listings l on l.id = f.listing_id
      join public.profiles p on p.id = f.user_id
      join auth.users u on u.id = f.user_id
      left join public.profile_private pp on pp.user_id = f.user_id
    union all
    select 'store'::text, s.id, s.status, s.created_at, s.store_name, s.months, s.user_id, p.name, u.email::text, pp.phone, null::bigint
      from public.store_requests s
      join public.profiles p on p.id = s.user_id
      join auth.users u on u.id = s.user_id
      left join public.profile_private pp on pp.user_id = s.user_id
    order by 4 desc
    limit 200;
end; $$;

-- ---------- 2) uploads ----------
update storage.buckets
   set file_size_limit = 6291456,
       allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/gif', 'image/heic']
 where id = 'listing-images';

-- No table needs TRUNCATE / TRIGGER / REFERENCES from the app.
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('revoke truncate, trigger, references on public.%I from anon, authenticated', t);
  end loop;
end $$;
revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- Error reports: keep them short.
alter table public.app_errors drop constraint if exists app_errors_size;
alter table public.app_errors add constraint app_errors_size check (length(coalesce(message, '')) <= 2000) not valid;

-- ---------- 3) review of new sellers' ads ----------
alter table public.profiles add column if not exists trusted boolean not null default false;
alter table public.profiles add column if not exists approved_count int not null default 0;
-- People who already sell are trusted; admins and stores always are.
update public.profiles p set trusted = true
 where not p.trusted and (p.is_admin or p.is_store
        or exists (select 1 from public.listings l where l.seller_id = p.id and l.status <> 'removed'));

alter table public.listings drop constraint if exists listings_status_check;
alter table public.listings add constraint listings_status_check
  check (status in ('active', 'reserved', 'sold', 'removed', 'pending'));

create policy "listings readable" on public.listings for select
  using (status not in ('removed', 'pending') or seller_id = auth.uid() or private.is_admin());

create or replace function private.guard_listing_status()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  p public.profiles;
begin
  if auth.uid() is null or private.is_admin() then return new; end if; -- server jobs + admins
  select * into p from public.profiles where id = new.seller_id;
  if tg_op = 'INSERT' then
    if coalesce(p.is_banned, false) then raise exception 'banned'; end if;
    if not (coalesce(p.trusted, false) or (p.is_store and coalesce(p.store_until, now()) >= now())) then
      new.status := 'pending';
    elsif new.status in ('removed', 'pending') then
      new.status := 'active';
    end if;
  else
    if old.status = 'removed' or new.status = 'removed' then raise exception 'listing_removed'; end if;
    -- Still waiting for review: the seller can edit it but not publish it.
    if old.status = 'pending' then new.status := 'pending'; end if;
    if new.status = 'pending' and old.status <> 'pending' then new.status := old.status; end if;
  end if;
  return new;
end; $$;

-- Saved-search / follower notifications only for published ads; admins hear about ads to review.
create or replace function private.on_listing_created()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'pending' then
    perform private.call_notify(jsonb_build_object('type', 'review_needed', 'listing_id', new.id));
  else
    perform private.call_notify(jsonb_build_object('type', 'new_listing', 'listing_id', new.id));
  end if;
  return new;
end; $$;

create or replace function public.admin_pending_listings()
returns table (id bigint, title text, price numeric, created_at timestamptz, seller_id uuid, seller_name text,
               seller_email text, image text, category_id int)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select l.id, l.title, l.price::numeric, l.created_at, l.seller_id, p.name, u.email::text,
           (select i.url from public.listing_images i where i.listing_id = l.id order by i.sort_order limit 1),
           l.category_id
      from public.listings l
      join public.profiles p on p.id = l.seller_id
      join auth.users u on u.id = l.seller_id
     where l.status = 'pending'
     order by l.created_at
     limit 200;
end; $$;

create or replace function public.admin_approve_listing(p_id bigint, p_trust boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare s uuid;
begin
  perform private.assert_admin();
  update public.listings set status = 'active', bumped_at = now() where id = p_id and status = 'pending'
  returning seller_id into s;
  if s is null then return; end if;
  update public.profiles
     set approved_count = approved_count + 1,
         trusted = trusted or p_trust or approved_count + 1 >= 3
   where id = s;
  perform private.call_notify(jsonb_build_object('type', 'listing_approved', 'listing_id', p_id));
  perform private.call_notify(jsonb_build_object('type', 'new_listing', 'listing_id', p_id));
end; $$;

revoke execute on function public.admin_pending_listings() from public, anon;
revoke execute on function public.admin_approve_listing(bigint, boolean) from public, anon;
grant execute on function public.admin_pending_listings() to authenticated;
grant execute on function public.admin_approve_listing(bigint, boolean) to authenticated;

-- Admin users list: trusted flag + private phone.
drop function if exists public.admin_find_users(text);
create or replace function public.admin_find_users(p_query text)
returns table (id uuid, email text, name text, phone text, verified boolean, is_admin boolean,
               is_store boolean, is_banned boolean, created_at timestamptz, listings bigint, trusted boolean)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select p.id, u.email::text, p.name, pp.phone, p.verified, p.is_admin, p.is_store, p.is_banned, u.created_at,
           (select count(*) from public.listings l where l.seller_id = p.id), p.trusted
      from public.profiles p
      join auth.users u on u.id = p.id
      left join public.profile_private pp on pp.user_id = p.id
     where coalesce(p_query, '') = ''
        or u.email ilike '%' || p_query || '%'
        or p.name ilike '%' || p_query || '%'
        or pp.phone ilike '%' || p_query || '%'
     order by u.created_at desc
     limit 50;
end; $$;
revoke execute on function public.admin_find_users(text) from public, anon;
grant execute on function public.admin_find_users(text) to authenticated;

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
  elsif p_flag = 'trusted' then
    update public.profiles set trusted = p_value where id = p_user;
  else
    raise exception 'unknown_flag';
  end if;
end; $$;

-- Whether a seller has a phone (the number itself only through seller_phone).
-- Used by the API as a computed column: profiles(..., has_phone)
create or replace function public.has_phone(public.profiles)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profile_private pp where pp.user_id = $1.id and coalesce(pp.phone, '') <> '')
$$;
grant execute on function public.has_phone(public.profiles) to anon, authenticated;
