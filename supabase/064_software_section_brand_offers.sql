-- 064: "Software & Apps" section, and two more checked offers. Safe to rerun.
select private.add_category('برامج وتطبيقات',                          'Software & Apps',               null,              'apps',     9);
select private.add_category('برامج كمبيوتر ولابتوب (ويندوز، أوفيس)',   'PC & Laptop Software',          'Software & Apps', 'windows',  1);
select private.add_category('برامج حماية وأنتي فيروس',                 'Antivirus & Security',          'Software & Apps', 'shield',   2);
select private.add_category('برامج تصميم ومونتاج',                     'Design & Editing Software',     'Software & Apps', 'design',   3);
select private.add_category('تطبيقات واشتراكات موبايل',                'Mobile Apps & Subscriptions',   'Software & Apps', 'phone',    4);
select private.add_category('ألعاب واشتراكات ألعاب',                   'Games & Gaming Subscriptions',  'Software & Apps', 'games',    5);
select private.add_category('برمجة مواقع وتطبيقات',                    'Website & App Development',     'Software & Apps', 'code',     6);
select private.add_category('تسطيب برامج وصيانة سوفت وير',             'Software Installation & Support','Software & Apps', 'laptop',   7);
select private.add_category('برامج وتطبيقات تانية',                    'Other Software & Apps',         'Software & Apps', 'apps',     8);

-- Offers checked 2026-12-14 (never overwrites an existing entry):
-- adidas Egypt product pages: "FREE DELIVERY ON ORDERS OVER 999 EGP" (adidas.com.eg)
-- noon code OM30 (10% off, 5% for returning users) as shown on eg.pricena.com product pages
with offers(store, title, code, url, sort) as (
  values
  ('adidas', E'توصيل مجاني على الطلبات فوق 999 ج.م من متجر أديداس مصر الرسمي، والدفع عند الاستلام\nFree delivery over EGP 999 on adidas Egypt, cash on delivery', '', 'https://adidas.com.eg/', 24),
  ('noon', E'خصم 10% لأول طلب و5% للعملاء الحاليين على نون مصر\n10% off for new users, 5% for returning users on noon Egypt', 'OM30', 'https://www.noon.com/egypt-ar/', 25)
)
insert into public.coupons(store, title, code, url, region, expires_at, active, sort)
select o.store, o.title, nullif(o.code, ''), o.url, 'EG', '2026-12-31 23:59:59+02'::timestamptz, true, o.sort
from offers o
where not exists (select 1 from public.coupons c
                  where lower(trim(c.store)) = lower(o.store)
                    and upper(coalesce(trim(c.code), '')) = upper(o.code)
                    and (o.code <> '' or c.title = o.title));

select (select count(*) from public.categories c join public.categories p on p.id = c.parent_id where p.name_en = 'Software & Apps') as software_subs,
       (select count(*) from public.coupons where active and region = 'EG' and expires_at > now()) as egypt_coupons;
