-- 032: builders & contractors, craftsmen, tenders, leather goods and bags.
-- Category pages now search each section's own shops with its Arabic name, so the old results
-- (found by English names: books for "body parts", fridges for "interior"...) are removed.

select private.add_category('مقاولين وبنايين',     'Contractors & Builders', 'Services', 'construction', 7);
select private.add_category('صنايعية (سباك، كهربائي، نجار، نقاش)', 'Craftsmen', 'Services', 'repair', 8);

select private.add_category('مناقصات ومزادات',     'Tenders',                null,      'gavel',   28);
select private.add_category('مناقصات حكومية',      'Government Tenders',     'Tenders', 'gavel',   1);
select private.add_category('مناقصات شركات',       'Company Tenders',        'Tenders', 'business', 2);
select private.add_category('مزادات',              'Auctions',               'Tenders', 'gavel',   3);
select private.add_category('طلب عروض أسعار',      'Requests for Quotes',    'Tenders', 'handshake', 4);

select private.add_category('منتجات جلد (محافظ، أحزمة، شنط)', 'Leather Goods', 'Fashion', 'leather', 6);
select private.add_category('شنط',                 'Bags',                   'Fashion', 'bag',     7);

-- Old store results saved for category pages (except the fresh car, farm and food ones).
delete from public.external_products
 where category_id is not null
   and updated_at < now() - interval '2 days';

delete from public.external_search_cache
 where query not like 'jobs:%' and query not like 'deals:%'
   and lower(query) in (select lower(name_en) from public.categories);
