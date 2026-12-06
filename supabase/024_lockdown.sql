-- 024: second security pass (tester report).
--  1. Seller phone: max 5 different sellers a day per account (every reveal is logged in phone_reveals).
--  2. Admins move to their own hidden table. profiles.is_admin stays only so older app versions
--     don't break (it is always false now), so it can be readable again.
--  3. Deny by default: the app roles lose every table right, then get back only what the app uses.
--  4. Storage: users can see and delete their own files (delete used to "succeed" without deleting).

-- ---------- 2) admins ----------
create table if not exists public.admins (
  user_id    uuid primary key references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.admins enable row level security;
revoke all on public.admins from anon, authenticated;
insert into public.admins (user_id) select id from public.profiles where is_admin on conflict do nothing;
insert into public.admins (user_id)
  select p.id from public.profiles p join auth.users u on u.id = p.id where lower(u.email) = 'nour0gad@gmail.com'
on conflict do nothing;

create or replace function private.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid())
$$;

create or replace function private.assert_admin()
returns void language plpgsql security definer set search_path = public as $$
begin
  if not private.is_admin() then raise exception 'not_admin'; end if;
end; $$;

-- The owner is always an admin (also if the account is made again).
create or replace function private.owner_admin()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from auth.users where id = new.id and lower(email) = 'nour0gad@gmail.com') then
    insert into public.admins (user_id) values (new.id) on conflict do nothing;
  end if;
  return null;
end; $$;
drop trigger if exists profiles_owner_admin on public.profiles;
create trigger profiles_owner_admin after insert on public.profiles
  for each row execute function private.owner_admin();

-- is_admin on profiles is now always false.
update public.profiles set is_admin = false where is_admin;
create or replace function private.no_admin_flag()
returns trigger language plpgsql as $$ begin new.is_admin := false; return new; end; $$;
drop trigger if exists profiles_no_admin_flag on public.profiles;
create trigger profiles_no_admin_flag before insert or update of is_admin on public.profiles
  for each row execute function private.no_admin_flag();

create or replace function private.check_listing_content()
returns trigger language plpgsql security definer set search_path = public as $$
declare w text;
begin
  if private.is_admin() or auth.uid() is null then return new; end if;
  select b.word into w from public.blocked_words b
   where public.ar_norm(new.title || ' ' || coalesce(new.description, '')) like '%' || public.ar_norm(b.word) || '%'
   limit 1;
  if w is not null then raise exception 'bad_words'; end if;
  if tg_op = 'INSERT' and exists (
       select 1 from public.listings l
        where l.seller_id = new.seller_id and l.status in ('active', 'reserved', 'pending')
          and public.ar_norm(l.title) = public.ar_norm(new.title)
          and l.created_at > now() - interval '7 days') then
    raise exception 'duplicate_listing';
  end if;
  return new;
end; $$;

create or replace function private.check_listing_limit()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  is_active_store boolean;
  active_count int;
begin
  select (p.is_store and coalesce(p.store_until, now()) >= now())
    into is_active_store from public.profiles p where p.id = new.seller_id;
  if coalesce(is_active_store, false) or exists (select 1 from public.admins where user_id = new.seller_id) then
    return new;
  end if;
  select count(*) into active_count from public.listings
   where seller_id = new.seller_id and status in ('active', 'pending');
  if active_count >= 20 then
    raise exception 'listing_limit' using hint = 'Free accounts can have 20 active listings';
  end if;
  return new;
end; $$;

create or replace function public.admin_set_flag(p_user uuid, p_flag text, p_value boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  if p_flag = 'verified' then
    update public.profiles set verified = p_value where id = p_user;
  elsif p_flag = 'is_admin' then
    if p_user = auth.uid() and not p_value then raise exception 'cannot_remove_self'; end if;
    if p_value then
      insert into public.admins (user_id) values (p_user) on conflict do nothing;
    else
      delete from public.admins where user_id = p_user;
    end if;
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

drop function if exists public.admin_find_users(text);
create or replace function public.admin_find_users(p_query text)
returns table (id uuid, email text, name text, phone text, verified boolean, is_admin boolean,
               is_store boolean, is_banned boolean, created_at timestamptz, listings bigint, trusted boolean)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select p.id, u.email::text, p.name, pp.phone, p.verified,
           exists (select 1 from public.admins a where a.user_id = p.id),
           p.is_store, p.is_banned, u.created_at,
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
    'is_admin', private.is_admin(),
    'is_banned', p.is_banned,
    'trusted', p.trusted
  );
end; $$;

-- ---------- 1) phone: 5 different sellers a day ----------
create or replace function public.seller_phone(p_user uuid)
returns text language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  if p_user = auth.uid() then return (select phone from public.profile_private where user_id = p_user); end if;
  if coalesce((select is_banned from public.profiles where id = auth.uid()), false) then raise exception 'banned'; end if;
  if not exists (select 1 from public.phone_reveals where viewer = auth.uid() and target = p_user and day = current_date) then
    select count(*) into n from public.phone_reveals where viewer = auth.uid() and day = current_date;
    if n >= 5 and not private.is_admin() then raise exception 'phone_limit'; end if;
    insert into public.phone_reveals (viewer, target) values (auth.uid(), p_user) on conflict do nothing;
  end if;
  return (select phone from public.profile_private where user_id = p_user);
end; $$;

-- ---------- 3) deny by default ----------
do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'public' and tablename not in ('listings', 'profiles') loop
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;
-- listings / profiles keep their column-level rights; drop any table-level extras.
revoke insert, update, delete on public.profiles from anon, authenticated;
revoke insert, update, delete on public.listings from anon;

-- Readable by everyone (row rules still apply).
grant select on public.categories, public.car_makes, public.car_models, public.listing_images,
                public.banners, public.coupons, public.app_config, public.external_products,
                public.external_jobs, public.seller_reviews, public.game_scores
  to anon, authenticated;
-- Logged-in users (row rules limit them to their own rows / admins).
grant select, insert, update, delete on public.favorites, public.follows, public.saved_searches,
                public.user_blocks, public.user_cars to authenticated;
grant select, insert on public.conversations, public.messages, public.feature_requests, public.store_requests
  to authenticated;
grant insert on public.reports, public.user_reports to authenticated;
grant insert, update, delete on public.seller_reviews to authenticated;
grant insert, delete on public.listing_images to authenticated;
grant insert, update, delete on public.banners, public.coupons, public.daily_pushes to authenticated;
grant select on public.daily_pushes, public.group_members, public.listing_views to authenticated;
grant usage on all sequences in schema public to authenticated;
grant delete on public.listings to authenticated;
-- Error reports from the app (also before login).
grant insert on public.app_errors to anon, authenticated;

-- Older app versions ask for these of their own profile; is_admin is always false now.
grant select (is_admin, email_opt_out) on public.profiles to authenticated;

-- ---------- 4) storage: see + delete own files ----------
drop policy if exists "listing images read own folder" on storage.objects;
create policy "listing images read own folder" on storage.objects for select to authenticated
  using (bucket_id = 'listing-images' and (storage.foldername(name))[1] = (auth.uid())::text);
drop policy if exists "listing images delete own folder" on storage.objects;
create policy "listing images delete own folder" on storage.objects for delete to authenticated
  using (bucket_id = 'listing-images' and (storage.foldername(name))[1] = (auth.uid())::text);
drop policy if exists "chat photos read own" on storage.objects;
create policy "chat photos read own" on storage.objects for select to authenticated
  using (bucket_id = 'listing-images' and (storage.foldername(name))[1] = 'chat' and owner_id = (auth.uid())::text);
drop policy if exists "chat photos delete own" on storage.objects;
create policy "chat photos delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'listing-images' and (storage.foldername(name))[1] = 'chat' and owner_id = (auth.uid())::text);
