-- A phone number typed in the price box by mistake (e.g. 01158663833 → 1,158,663,833 EGP). Safe to rerun.
create or replace function private.price_is_phone(p numeric)
returns boolean language sql immutable as $$
  select p is not null and p = trunc(p) and (
    trunc(p)::text ~ '^1[0125][0-9]{8}$'      -- Egypt mobile without the 0 (01xxxxxxxxx)
    or trunc(p)::text ~ '^201[0125][0-9]{8}$' -- Egypt with country code
    or trunc(p)::text ~ '^5[0-9]{8}$'         -- Saudi mobile without the 0 (05xxxxxxxx)
    or trunc(p)::text ~ '^9665[0-9]{8}$');    -- Saudi with country code
$$;

create or replace function private.listing_price_guard()
returns trigger language plpgsql as $$
begin
  if private.price_is_phone(new.price) and (tg_op = 'INSERT' or new.price is distinct from old.price) then
    raise exception 'price_phone';
  end if;
  return new;
end; $$;
drop trigger if exists listing_price_guard on public.listings;
create trigger listing_price_guard before insert or update of price on public.listings
  for each row execute function private.listing_price_guard();

-- Fix listings that already have a phone number as their price: price "by agreement" (0), and tell the seller.
do $$
declare r record;
begin
  for r in select id, seller_id, title from public.listings where private.price_is_phone(price) loop
    alter table public.listings disable trigger listing_price_guard;
    update public.listings set price = 0, old_price = null where id = r.id;
    alter table public.listings enable trigger listing_price_guard;
    perform private.auto_message(r.seller_id, 'price_fix',
      'أهلاً 👋 في إعلانك «' || r.title || '» كان مكتوب رقم موبايل في خانة السعر، فخلّينا السعر «بالاتفاق» مؤقتاً. '
      || 'ادخل على الإعلان ← تعديل واكتب السعر الحقيقي. رقمك بيظهر للمشتري لوحده من زرار الاتصال، مش محتاج تكتبه. فريق قطعتك');
  end loop;
end $$;

select json_build_object(
  'still_phone', (select count(*) from public.listings where private.price_is_phone(price)),
  'l117', (select price from public.listings where id = 117));
