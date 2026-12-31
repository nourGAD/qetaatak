-- 138: (1) a store's number has no daily limit (it's a business number; the limit protects individuals).
--      (2) full store page: social links (Facebook, Instagram, TikTok, Telegram, website) + address and map spot.
--          Links are allowed here on the store page only — never inside ads.
--      (3) archive a product until it's available again (hidden from everyone but its owner).
-- Safe to run twice.

-- (1)
create or replace function public.seller_phone(p_user uuid, p_listing int default null)
returns text language plpgsql security definer set search_path = public as $$
declare n int; lim int; young boolean;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  if p_user = auth.uid() then return (select phone from public.profile_private where user_id = p_user); end if;
  if p_listing is not null and exists (select 1 from public.listings where id = p_listing and seller_id = p_user and hide_phone) then
    return null;
  end if;
  if coalesce((select is_banned from public.profiles where id = auth.uid()), false) then raise exception 'banned'; end if;
  -- Stores: no limit (still counted, so the store sees how many asked for its number).
  if exists (select 1 from public.profiles where id = p_user and is_store and (store_until is null or store_until > now())) then
    insert into public.phone_reveals (viewer, target) values (auth.uid(), p_user) on conflict do nothing;
    return (select phone from public.profile_private where user_id = p_user);
  end if;
  if not exists (select 1 from public.phone_reveals where viewer = auth.uid() and target = p_user and day = current_date) then
    select count(*) into n from public.phone_reveals where viewer = auth.uid() and day = current_date;
    young := coalesce((select created_at > now() - interval '1 day' from auth.users where id = auth.uid()), true);
    lim := private.user_limit(auth.uid(), 'phone', case when young then 2 else 5 end);
    if n >= lim and not private.is_admin() then raise exception 'phone_limit'; end if;
    insert into public.phone_reveals (viewer, target) values (auth.uid(), p_user) on conflict do nothing;
  end if;
  return (select phone from public.profile_private where user_id = p_user);
end; $$;

-- (2)
alter table public.profiles add column if not exists store_links jsonb;
alter table public.profiles add column if not exists store_address text;
alter table public.profiles add column if not exists store_lat double precision;
alter table public.profiles add column if not exists store_lng double precision;
grant select (store_links, store_address, store_lat, store_lng) on public.profiles to anon, authenticated;

create or replace function public.update_store_page(p_links jsonb, p_address text, p_lat double precision, p_lng double precision)
returns void language plpgsql security definer set search_path = public as $$
declare k text; v text; clean jsonb := '{}'::jsonb;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  -- Only known kinds, only http(s) links, sensible lengths.
  for k, v in select key, value #>> '{}' from jsonb_each(coalesce(p_links, '{}'::jsonb)) loop
    v := trim(coalesce(v, ''));
    if k in ('facebook', 'instagram', 'tiktok', 'telegram', 'youtube', 'website') and v <> '' then
      if v !~* '^https?://' then v := 'https://' || v; end if;
      if length(v) > 200 or v ~ '\s' then raise exception 'bad_link'; end if;
      clean := clean || jsonb_build_object(k, v);
    end if;
  end loop;
  if p_lat is not null and (p_lat not between -90 and 90 or p_lng is null or p_lng not between -180 and 180) then
    raise exception 'bad_location';
  end if;
  update public.profiles
     set store_links = nullif(clean, '{}'::jsonb),
         store_address = nullif(left(trim(coalesce(p_address, '')), 200), ''),
         store_lat = p_lat, store_lng = case when p_lat is null then null else p_lng end
   where id = auth.uid();
end $$;
revoke all on function public.update_store_page(jsonb, text, double precision, double precision) from public, anon;
grant execute on function public.update_store_page(jsonb, text, double precision, double precision) to authenticated;

-- (3)
alter table public.listings drop constraint if exists listings_status_check;
alter table public.listings add constraint listings_status_check
  check (status in ('active', 'reserved', 'sold', 'removed', 'pending', 'archived'));
drop policy if exists "listings readable" on public.listings;
create policy "listings readable" on public.listings for select
  using (status not in ('removed', 'pending', 'archived') or seller_id = auth.uid() or private.is_admin());

select json_build_object('store_cols', (select count(*) from information_schema.columns
  where table_name = 'profiles' and column_name in ('store_links', 'store_address', 'store_lat', 'store_lng')));
