-- Fire safety & civil defense section; motorcycle parts moved up; rewards for الزهرة البيضاء (claimed bronze, silver, starter). Safe to rerun.
select private.add_category('مهمات حريق ودفاع مدني', 'Fire Safety & Civil Defense', null, 'fire', 17);
select private.add_category('طفايات حريق',            'Fire Extinguishers',        'Fire Safety & Civil Defense', 'fire',  1);
select private.add_category('أنظمة إنذار حريق',       'Fire Alarm Systems',        'Fire Safety & Civil Defense', 'alarm', 2);
select private.add_category('خراطيم وصناديق حريق',    'Fire Hoses & Cabinets',     'Fire Safety & Civil Defense', 'fire',  3);
select private.add_category('مهمات وقاية وسلامة',     'Safety Gear & PPE',         'Fire Safety & Civil Defense', 'shield',4);
select private.add_category('لافتات وإضاءة طوارئ',    'Emergency Signs & Lights',  'Fire Safety & Civil Defense', 'lamp',  5);
select private.add_category('تركيب وصيانة وتراخيص',   'Fire Safety Services',      'Fire Safety & Civil Defense', 'tools', 6);

update public.categories set sort = 2
 where name_en = 'Motorcycle Parts' and parent_id = (select id from public.categories where name_en = 'Vehicles' and parent_id is null order by id limit 1);

-- Silver + starter: verified store for a month. Bronze: newest listing featured 3 days.
update public.profiles set is_store = true, verified = true, store_until = now() + interval '30 days'
 where id = '6ed89eaa-30cf-4f08-88ad-4b4866d4bbac' and store_until is null;
update public.listings set featured_until = now() + interval '3 days'
 where id = (select id from public.listings where seller_id = '6ed89eaa-30cf-4f08-88ad-4b4866d4bbac' and status = 'active' order by created_at desc limit 1)
   and featured_until is null;

select json_build_object(
  'fire', (select count(*) from public.categories c where c.name_en = 'Fire Safety & Civil Defense' or c.parent_id = (select id from public.categories where name_en = 'Fire Safety & Civil Defense' limit 1)),
  'zahra', (select json_build_object('is_store', is_store, 'until', store_until) from public.profiles where id = '6ed89eaa-30cf-4f08-88ad-4b4866d4bbac'));
