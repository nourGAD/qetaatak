-- 028: a new ad needs the seller's phone (for WhatsApp / call from the ad).
-- The app asks for it on the ad form; this stops older app versions from skipping it.
create or replace function private.require_seller_phone()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- Service jobs and admins are not blocked.
  if auth.uid() is null or private.is_admin() then return new; end if;
  if not exists (select 1 from public.profile_private pp
                 where pp.user_id = new.seller_id and coalesce(trim(pp.phone), '') <> '') then
    raise exception 'phone_required';
  end if;
  return new;
end; $$;

drop trigger if exists listings_need_phone on public.listings;
create trigger listings_need_phone before insert on public.listings
  for each row execute function private.require_seller_phone();
