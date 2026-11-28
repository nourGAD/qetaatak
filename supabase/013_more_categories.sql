-- =====================================================================
-- قطعتك — migration 013: more categories. Safe to run twice.
-- =====================================================================

-- More electronics
select private.add_category('ساعات ذكية',          'Smart Watches',          'Mobiles & Electronics', 'watch',     8);
select private.add_category('سماعات وصوتيات',      'Headphones & Audio',     'Mobiles & Electronics', 'headphones',9);
select private.add_category('راوترات وإنترنت',     'Routers & Networking',   'Mobiles & Electronics', 'router',    10);
select private.add_category('قطع كمبيوتر',         'Computer Parts',         'Mobiles & Electronics', 'memory',    11);
select private.add_category('طابعات وأجهزة مكتب',  'Printers & Office',      'Mobiles & Electronics', 'print',     12);

-- Building & finishing
select private.add_category('بناء وتشطيبات',       'Building & Finishing',   null,                   'construction', 16);
select private.add_category('سيراميك وبورسلين',    'Tiles & Ceramics',       'Building & Finishing', 'grid',     1);
select private.add_category('أدوات صحية',          'Bathroom & Plumbing',    'Building & Finishing', 'plumbing', 2);
select private.add_category('دهانات',              'Paints',                 'Building & Finishing', 'paint',    3);
select private.add_category('كهرباء وإضاءة',       'Electrical & Lighting',  'Building & Finishing', 'lamp',     4);
select private.add_category('أبواب وشبابيك وألوميتال','Doors & Windows',      'Building & Finishing', 'door',     5);
select private.add_category('طاقة شمسية',          'Solar Energy',           'Building & Finishing', 'solar',    6);
select private.add_category('مواد بناء',           'Building Materials',     'Building & Finishing', 'construction', 7);

-- Agriculture & livestock
select private.add_category('زراعة ومواشي',        'Agriculture & Livestock',null,                      'farm',  17);
select private.add_category('مواشي',               'Livestock',              'Agriculture & Livestock', 'farm',  1);
select private.add_category('دواجن وطيور',         'Poultry',                'Agriculture & Livestock', 'bird',  2);
select private.add_category('أعلاف وأسمدة',        'Feed & Fertilizers',     'Agriculture & Livestock', 'grass', 3);
select private.add_category('نباتات وشتلات',       'Plants & Seedlings',     'Agriculture & Livestock', 'plant', 4);
select private.add_category('معدات زراعية',        'Farm Equipment',         'Agriculture & Livestock', 'tractor', 5);

-- Homemade food
select private.add_category('أكل بيتي',            'Homemade Food',          null,            'food',   18);
select private.add_category('وجبات بيتي',          'Home Meals',             'Homemade Food', 'food',   1);
select private.add_category('حلويات وتورت',        'Desserts & Cakes',       'Homemade Food', 'cake',   2);
select private.add_category('مخبوزات',             'Bakery',                 'Homemade Food', 'bakery', 3);
select private.add_category('مخللات ومربى',        'Pickles & Jams',         'Homemade Food', 'food',   4);

-- Watches & jewelry
select private.add_category('ساعات ومجوهرات',      'Watches & Jewelry',      null,                'diamond', 19);
select private.add_category('ساعات',               'Watches',                'Watches & Jewelry', 'watch',   1);
select private.add_category('دهب',                 'Gold',                   'Watches & Jewelry', 'diamond', 2);
select private.add_category('فضة',                 'Silver',                 'Watches & Jewelry', 'diamond', 3);
select private.add_category('إكسسوارات',           'Accessories',            'Watches & Jewelry', 'bag',     4);

-- Education
select private.add_category('تعليم وكورسات',       'Education & Courses',    null,                  'school', 20);
select private.add_category('كورسات',              'Courses',                'Education & Courses', 'school', 1);
select private.add_category('كتب دراسية',          'School Books',           'Education & Courses', 'book',   2);
select private.add_category('أدوات مدرسية',        'School Supplies',        'Education & Courses', 'pencil', 3);
select private.add_category('لغات',                'Languages',              'Education & Courses', 'language', 4);

-- Business & industrial
select private.add_category('مشاريع وبيزنس',       'Business & Industrial',  null,                    'business', 21);
select private.add_category('محلات للتنازل',       'Businesses for Sale',    'Business & Industrial', 'shop',     1);
select private.add_category('خطوط إنتاج ومصانع',   'Factory Equipment',      'Business & Industrial', 'factory',  2);
select private.add_category('بضاعة بالجملة',       'Wholesale',              'Business & Industrial', 'inventory',3);
select private.add_category('شراكات',              'Partnerships',           'Business & Industrial', 'handshake',4);

-- Gifts & occasions
select private.add_category('هدايا ومناسبات',      'Gifts & Occasions',      null,                'gift',  22);
select private.add_category('هدايا',               'Gifts',                  'Gifts & Occasions', 'gift',  1);
select private.add_category('ورد',                 'Flowers',                'Gifts & Occasions', 'flower',2);
select private.add_category('مستلزمات أفراح',      'Wedding Supplies',       'Gifts & Occasions', 'event', 3);

-- Free stuff (give away things you don't need)
select private.add_category('ببلاش',               'Free Stuff',             null, 'volunteer', 23);

-- Health & medical supplies (moved out of tools for easier finding)
select private.add_category('صحة ومستلزمات طبية',  'Health & Medical',       null,               'medical', 24);
select private.add_category('أجهزة طبية',          'Medical Devices',        'Health & Medical', 'medical', 1);
select private.add_category('كراسي متحركة ومساعدات','Mobility Aids',          'Health & Medical', 'accessible', 2);
select private.add_category('مستلزمات صحية',       'Health Supplies',        'Health & Medical', 'health', 3);

update public.categories c set sort = v.sort
from (values ('Vehicles',1), ('Real Estate',2), ('Mobiles & Electronics',3), ('Home Appliances',4),
             ('Furniture & Home',5), ('Fashion',6), ('Beauty & Personal Care',7), ('Kids & Baby',8),
             ('Jobs',9), ('Services',10), ('Building & Finishing',11), ('Watches & Jewelry',12),
             ('Sports & Fitness',13), ('Pets',14), ('Homemade Food',15), ('Agriculture & Livestock',16),
             ('Education & Courses',17), ('Business & Industrial',18), ('Gifts & Occasions',19),
             ('Health & Medical',20), ('Crochet & Handmade',21), ('Books & Hobbies',22),
             ('Tools & Equipment',23), ('Free Stuff',24), ('Other',99)) as v(name, sort)
where c.name_en = v.name and c.parent_id is null;

select 'ok' as migration_013;
