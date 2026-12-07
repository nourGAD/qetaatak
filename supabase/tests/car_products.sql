select json_agg(x) from (
  select source, left(title, 60) t, left(query, 20) q, category_id c
    from public.external_products
   where (category_id in (select public.category_subtree((select id from public.categories where name_en = 'Vehicles' and parent_id is null order by id limit 1)))
      or query ~* '(عربي|سيار|تويوتا|هيونداي|كيا|نيسان|مرسيدس|bmw|كورولا|\mcars?\M)')
     and source not in ('Hatla2ee','ContactCars','YallaMotor')
     and title !~* '(فلتر|filter)'
   order by updated_at desc limit 45) x;
