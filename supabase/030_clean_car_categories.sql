-- 030: car category pages used to search the category's English name ("body parts", "electrical"...)
-- in every shop, which saved books, air conditioners and toys. Remove those; the pages now search car sites.
with v as (
  select public.category_subtree((select id from public.categories where name_en = 'Vehicles' and parent_id is null order by id limit 1)) as id
)
delete from public.external_products p
 using v
 where p.category_id = v.id
   and p.source not in ('Hatla2ee', 'ContactCars', 'YallaMotor');

delete from public.external_search_cache c
 where lower(c.query) in (
   select lower(name_en) from public.categories
    where id in (select public.category_subtree((select id from public.categories where name_en = 'Vehicles' and parent_id is null order by id limit 1))));
