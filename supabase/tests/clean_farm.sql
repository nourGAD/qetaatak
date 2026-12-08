-- Drop the noon results saved for the farm sections (garlic peelers, silicone thumbs...).
delete from public.external_products
 where source = 'noon'
   and category_id in (select public.category_subtree((select id from public.categories where name_en = 'Agriculture & Livestock' and parent_id is null order by id limit 1)));
