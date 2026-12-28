-- A seller can hide their number on a listing: contact only by chat / in-app call. Safe to rerun.
alter table public.listings add column if not exists hide_phone boolean not null default false;
grant insert (hide_phone) on public.listings to authenticated;
grant update (hide_phone) on public.listings to authenticated;

-- The number is not given out for a listing that hides it.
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
    if n >= 40 and not private.is_admin() then raise exception 'phone_limit'; end if;
    insert into public.phone_reveals (viewer, target) values (auth.uid(), p_user) on conflict do nothing;
  end if;
  return (select phone from public.profile_private where user_id = p_user);
end; $$;
drop function if exists public.seller_phone(uuid);
revoke execute on function public.seller_phone(uuid, int) from public, anon;
grant execute on function public.seller_phone(uuid, int) to authenticated;

select json_build_object('ok', (select count(*) from information_schema.columns where table_name = 'listings' and column_name = 'hide_phone'));
