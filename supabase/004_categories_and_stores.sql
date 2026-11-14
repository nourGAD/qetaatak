-- =====================================================================
-- قطعتك — migration 004: general marketplace
--   1) Category tree (main categories → sub-categories), car parts move under
--      "عربيات ← قطع غيار"
--   2) external_products: products from online stores (shown with store name,
--      price, star rating and a link to the original page)
--   3) Verified sellers (badge + "verified only" filter)
--   4) Alerts match a whole category branch
-- Run once in Supabase → SQL Editor, after 001–003.
-- =====================================================================

-- ---------- 1) Category tree -----------------------------------------

alter table public.categories add column if not exists parent_id      int references public.categories(id) on delete cascade;
alter table public.categories add column if not exists icon           text;
alter table public.categories add column if not exists sort           int not null default 100;
alter table public.categories add column if not exists vehicle_fields boolean not null default false;
create index if not exists categories_parent_idx on public.categories (parent_id);

-- Helper: insert a category under a parent (looked up by English name) if it doesn't exist.
create or replace function private.add_category(
  p_ar text, p_en text, p_parent_en text, p_icon text, p_sort int, p_vehicle boolean default false)
returns int language plpgsql as $$
declare
  v_parent int;
  v_id int;
begin
  if p_parent_en is not null then
    select id into v_parent from public.categories where name_en = p_parent_en order by id limit 1;
  end if;
  select id into v_id from public.categories
   where name_en = p_en and parent_id is not distinct from v_parent;
  if v_id is null then
    insert into public.categories (name_ar, name_en, parent_id, icon, sort, vehicle_fields)
    values (p_ar, p_en, v_parent, p_icon, p_sort, p_vehicle) returning id into v_id;
  end if;
  return v_id;
end; $$;

-- Main categories
select private.add_category('عربيات',              'Vehicles',               null, 'car',        1, true);
select private.add_category('موبايلات وإلكترونيات', 'Mobiles & Electronics',  null, 'phone',      2);
select private.add_category('أجهزة منزلية',         'Home Appliances',        null, 'appliance',  3);
select private.add_category('أثاث وفرش',            'Furniture & Home',       null, 'sofa',       4);
select private.add_category('كروشيه وهاند ميد',     'Crochet & Handmade',     null, 'handmade',   5);
select private.add_category('أزياء وموضة',          'Fashion',                null, 'fashion',    6);
select private.add_category('أطفال',                'Kids & Baby',            null, 'kids',       7);
select private.add_category('رياضة',                'Sports & Fitness',       null, 'sports',     8);
select private.add_category('حاجات تانية',          'Other',                  null, 'other',     99);

-- Vehicles
select private.add_category('قطع غيار',       'Spare Parts',     'Vehicles', 'parts',      1, true);
select private.add_category('عربيات للبيع',   'Cars for Sale',   'Vehicles', 'car',        2, true);
select private.add_category('موتوسيكلات',     'Motorcycles',     'Vehicles', 'motorcycle', 3);

-- The original 12 part categories become children of "Spare Parts"
update public.categories c
   set parent_id = (select id from public.categories where name_en = 'Spare Parts' order by id limit 1),
       vehicle_fields = true
 where c.parent_id is null
   and c.name_en in ('Engine','Transmission','Suspension','Brakes','Electrical','A/C & Cooling',
                     'Body Parts','Lights','Filters & Oils','Tires & Rims','Interior','Accessories');

-- Mobiles & Electronics
select private.add_category('موبايلات',           'Mobile Phones',         'Mobiles & Electronics', 'phone',     1);
select private.add_category('لابتوب وكمبيوتر',    'Laptops & Computers',   'Mobiles & Electronics', 'laptop',    2);
select private.add_category('تابلت',              'Tablets',               'Mobiles & Electronics', 'tablet',    3);
select private.add_category('تليفزيونات وشاشات',  'TVs & Screens',         'Mobiles & Electronics', 'tv',        4);
select private.add_category('إكسسوارات موبايل',   'Phone Accessories',     'Mobiles & Electronics', 'headphones',5);
select private.add_category('كاميرات',            'Cameras',               'Mobiles & Electronics', 'camera',    6);
select private.add_category('ألعاب فيديو',        'Video Games',           'Mobiles & Electronics', 'games',     7);

-- Home Appliances
select private.add_category('ثلاجات وديب فريزر',  'Fridges & Freezers',    'Home Appliances', 'fridge',  1);
select private.add_category('غسالات',             'Washing Machines',      'Home Appliances', 'washer',  2);
select private.add_category('تكييفات',            'Air Conditioners',      'Home Appliances', 'ac',      3);
select private.add_category('بوتاجازات وأفران',   'Cookers & Ovens',       'Home Appliances', 'oven',    4);
select private.add_category('أجهزة مطبخ صغيرة',   'Small Kitchen Appliances','Home Appliances','blender',5);

-- Furniture & Home
select private.add_category('غرف نوم',            'Bedrooms',              'Furniture & Home', 'bed',     1);
select private.add_category('أنتريهات وصالونات',  'Living Rooms',          'Furniture & Home', 'sofa',    2);
select private.add_category('سفرة ومطابخ',        'Dining & Kitchens',     'Furniture & Home', 'dining',  3);
select private.add_category('سجاد ومفروشات',      'Carpets & Bedding',     'Furniture & Home', 'carpet',  4);
select private.add_category('ديكور وإضاءة',       'Decor & Lighting',      'Furniture & Home', 'lamp',    5);

-- Crochet & Handmade
select private.add_category('لبس كروشيه',         'Crochet Clothing',      'Crochet & Handmade', 'handmade', 1);
select private.add_category('شنط وإكسسوارات',     'Bags & Accessories',    'Crochet & Handmade', 'bag',      2);
select private.add_category('ديكور هاند ميد',     'Handmade Decor',        'Crochet & Handmade', 'decor',    3);
select private.add_category('خيوط وأدوات',        'Yarn & Supplies',       'Crochet & Handmade', 'yarn',     4);

-- Fashion
select private.add_category('رجالي',              'Men',                   'Fashion', 'men',    1);
select private.add_category('حريمي',              'Women',                 'Fashion', 'women',  2);
select private.add_category('أحذية',              'Shoes',                 'Fashion', 'shoes',  3);
select private.add_category('ساعات ونظارات',      'Watches & Eyewear',     'Fashion', 'watch',  4);

-- Kids & Baby
select private.add_category('ألعاب',              'Toys',                  'Kids & Baby', 'toys',     1);
select private.add_category('عربيات ومستلزمات أطفال','Strollers & Baby Gear','Kids & Baby', 'stroller', 2);
select private.add_category('لبس أطفال',          'Kids Clothing',         'Kids & Baby', 'kids',     3);

-- Sports & Fitness
select private.add_category('أجهزة رياضية',       'Fitness Equipment',     'Sports & Fitness', 'fitness', 1);
select private.add_category('عجل',                'Bicycles',              'Sports & Fitness', 'bike',    2);
select private.add_category('مستلزمات رياضية',    'Sports Gear',           'Sports & Fitness', 'sports',  3);

-- All ids in a category's branch (the category itself + every descendant).
create or replace function public.category_subtree(p_id int)
returns setof int language sql stable as $$
  with recursive t(id) as (
    select p_id
    union all
    select c.id from public.categories c join t on c.parent_id = t.id
  )
  select id from t;
$$;

-- ---------- 2) Products from online stores ----------------------------

create table if not exists public.external_products (
  id             bigserial primary key,
  provider       text not null default 'manual',  -- serpapi | feed | manual
  source         text not null,                   -- store name shown to users (noon, Jumia, B.TECH ...)
  title          text not null,
  price          numeric(12,2),
  currency       text not null default 'EGP',
  image_url      text,
  product_url    text not null,                   -- link to the store (affiliate link when available)
  rating         numeric(3,2),                    -- 0–5 stars, from the store
  reviews_count  int,
  category_id    int references public.categories(id) on delete set null,
  query          text,                            -- normalised search that found it (serpapi)
  updated_at     timestamptz not null default now(),
  unique (provider, product_url)
);
create index if not exists external_products_query_idx on public.external_products (query);
create index if not exists external_products_title_trgm on public.external_products using gin (title gin_trgm_ops);
create index if not exists external_products_category_idx on public.external_products (category_id);

alter table public.external_products enable row level security;
drop policy if exists "external products readable" on public.external_products;
create policy "external products readable" on public.external_products for select using (true);
-- No insert/update policies: only the Edge Function (service role) and admins write here.

-- Remembers when each search was last fetched from the outside API (to save quota).
create table if not exists public.external_search_cache (
  query       text primary key,
  fetched_at  timestamptz not null default now(),
  results     int not null default 0
);
alter table public.external_search_cache enable row level security; -- service role only

-- ---------- 3) Verified sellers --------------------------------------

alter table public.profiles add column if not exists verified boolean not null default false;
grant select (verified) on public.profiles to anon, authenticated;
-- (users can't update it: only admins, from the dashboard / SQL editor)

-- ---------- 4) Alerts match the whole category branch ----------------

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
    and (s.category_id is null or l.category_id in (select public.category_subtree(s.category_id)))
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
revoke execute on function public.matching_searches(bigint) from public, anon, authenticated;
grant  execute on function public.matching_searches(bigint) to service_role;
