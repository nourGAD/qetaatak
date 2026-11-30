-- =====================================================================
-- قطعتك — migration 016: coupon codes (Amazon & other stores) + offers category.
-- Safe to run twice.
-- =====================================================================

create table if not exists public.coupons (
  id          bigserial primary key,
  store       text not null,                 -- Amazon.eg, noon, Jumia ...
  title       text not null,                 -- "15% off electronics"
  code        text,                          -- the promo code (null = no code, just a link)
  url         text,                          -- where to use it (affiliate link)
  expires_at  timestamptz,
  active      boolean not null default true,
  copies      int not null default 0,        -- how many times people copied / opened it
  sort        int not null default 0,
  created_at  timestamptz not null default now()
);
alter table public.coupons enable row level security;
drop policy if exists "coupons readable" on public.coupons;
create policy "coupons readable" on public.coupons for select
  using ((active and (expires_at is null or expires_at > now()))
         or coalesce((select is_admin from public.profiles where id = auth.uid()), false));
drop policy if exists "coupons admin" on public.coupons;
create policy "coupons admin" on public.coupons for all
  using (coalesce((select is_admin from public.profiles where id = auth.uid()), false))
  with check (coalesce((select is_admin from public.profiles where id = auth.uid()), false));
grant select on public.coupons to anon, authenticated;
grant insert, update, delete on public.coupons to authenticated;
grant usage on sequence public.coupons_id_seq to authenticated;

create or replace function public.coupon_used(p_id bigint)
returns void language sql security definer set search_path = public as $$
  update public.coupons set copies = copies + 1 where id = p_id;
$$;
grant execute on function public.coupon_used(bigint) to anon, authenticated;

-- Offers posted by supermarkets and shops (store accounts) as normal listings.
select private.add_category('عروض وخصومات',      'Offers & Deals',        null,             'local_offer', 3);
select private.add_category('عروض سوبر ماركت',   'Supermarket Offers',    'Offers & Deals', 'shopping_cart', 1);
select private.add_category('عروض مطاعم وكافيهات','Restaurant Offers',     'Offers & Deals', 'restaurant',    2);
select private.add_category('عروض محلات ملابس',  'Clothing Store Offers', 'Offers & Deals', 'checkroom',     3);
select private.add_category('عروض إلكترونيات',   'Electronics Offers',    'Offers & Deals', 'devices',       4);
select private.add_category('عروض تانية',         'Other Offers',          'Offers & Deals', 'local_offer',   5);

-- Brand clothing
select private.add_category('ماركات أصلية',       'Original Brands',       'Fashion',        'checkroom',     0);

select 'ok' as migration_016;
