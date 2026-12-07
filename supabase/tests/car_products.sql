-- What store results are saved for car categories / car words (check for toys).
select json_agg(x) from (
  select source, left(title, 70) t, query, category_id
    from public.external_products
   where category_id in (select public.category_subtree((select id from public.categories where name_en = 'Vehicles' and parent_id is null order by id limit 1)))
      or query ~* '(عربي|سيار|تويوتا|هيونداي|كيا|نيسان|مرسيدس|bmw|كورولا|car)'
   order by updated_at desc limit 60) x;
