-- 031: livestock (sheep, cattle, camels...), fruits & vegetables, meat/dairy/eggs, and more farm sections.
-- Every section takes ads; the store search uses Dubizzle/OpenSooq for animals and supermarkets for fresh food.

-- Livestock types (under مواشي)
select private.add_category('أبقار وجاموس',        'Cattle & Buffalo',       'Livestock', 'farm', 1);
select private.add_category('أغنام وماعز',         'Sheep & Goats',          'Livestock', 'farm', 2);
select private.add_category('أضاحي',               'Eid Sacrifice Animals',  'Livestock', 'farm', 3);
select private.add_category('جمال',                'Camels',                 'Livestock', 'farm', 4);
select private.add_category('خيول وحمير',          'Horses & Donkeys',       'Livestock', 'pets', 5);
select private.add_category('أرانب',               'Rabbits',                'Livestock', 'pets', 6);

-- More farm sections
select private.add_category('أسماك ومزارع سمكية',  'Fish Farming',           'Agriculture & Livestock', 'fish',  6);
select private.add_category('مستلزمات بيطرية',     'Veterinary Supplies',    'Agriculture & Livestock', 'vet',   7);
select private.add_category('نحل وعسل',            'Beekeeping & Honey',     'Agriculture & Livestock', 'honey', 8);

-- Fruits & vegetables
select private.add_category('فواكه وخضار',         'Fruits & Vegetables',    null,                  'fruit', 17);
select private.add_category('فواكه',               'Fruits',                 'Fruits & Vegetables', 'fruit', 1);
select private.add_category('خضار',                'Vegetables',             'Fruits & Vegetables', 'grass', 2);
select private.add_category('بلح وتمور',           'Dates',                  'Fruits & Vegetables', 'fruit', 3);
select private.add_category('محاصيل بالجملة',      'Wholesale Crops',        'Fruits & Vegetables', 'inventory', 4);

-- Meat, dairy & eggs
select private.add_category('لحوم وألبان وبيض',    'Meat, Dairy & Eggs',     null,                  'meat', 18);
select private.add_category('لحوم',                'Meat',                   'Meat, Dairy & Eggs',  'meat', 1);
select private.add_category('فراخ وطيور مذبوحة',   'Poultry Meat',           'Meat, Dairy & Eggs',  'bird', 2);
select private.add_category('أسماك',               'Fish & Seafood',         'Meat, Dairy & Eggs',  'fish', 3);
select private.add_category('ألبان وجبن',          'Dairy & Cheese',         'Meat, Dairy & Eggs',  'egg',  4);
select private.add_category('بيض',                 'Eggs',                   'Meat, Dairy & Eggs',  'egg',  5);

-- Main order: the new food sections sit right after farming.
update public.categories c set sort = v.sort
from (values ('Agriculture & Livestock',16), ('Fruits & Vegetables',17), ('Meat, Dairy & Eggs',18),
             ('Homemade Food',19), ('Education & Courses',20), ('Business & Industrial',21),
             ('Gifts & Occasions',22), ('Health & Medical',23), ('Crochet & Handmade',24),
             ('Books & Hobbies',25), ('Tools & Equipment',26), ('Free Stuff',27)) as v(name, sort)
where c.name_en = v.name and c.parent_id is null;
