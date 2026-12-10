-- Distinguish the new business-specific sections from existing similarly named ones.
-- IDs and listings remain unchanged.
update public.categories
   set name_en = 'Commercial Solar Systems', name_ar = 'محطات طاقة شمسية تجارية'
 where name_en = 'Solar Energy'
   and parent_id in (select id from public.categories where name_en = 'Business & Industrial' and parent_id is null);
update public.categories
   set name_en = 'Hotel & Catering Equipment', name_ar = 'تجهيزات فنادق ومطابخ مركزية'
 where name_en = 'Restaurant Equipment'
   and parent_id in (select id from public.categories where name_en = 'Business & Industrial' and parent_id is null);
