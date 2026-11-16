-- =====================================================================
-- قطعتك — migration 006: more categories (real estate, jobs, services, ...)
-- Run once in Supabase → SQL Editor, after 005. Safe to run twice.
-- =====================================================================

-- Real estate
select private.add_category('عقارات',             'Real Estate',            null,          'home',       2);
select private.add_category('شقق للبيع',          'Apartments for Sale',    'Real Estate', 'apartment',  1);
select private.add_category('شقق للإيجار',        'Apartments for Rent',    'Real Estate', 'key',        2);
select private.add_category('فيلات وبيوت',        'Villas & Houses',        'Real Estate', 'villa',      3);
select private.add_category('أراضي',              'Land',                   'Real Estate', 'land',       4);
select private.add_category('محلات ومكاتب',       'Shops & Offices',        'Real Estate', 'shop',       5);
select private.add_category('شاليهات ومصايف',     'Chalets & Summer Homes', 'Real Estate', 'beach',      6);
select private.add_category('مدافن',              'Burial Plots',           'Real Estate', 'plot',       7);
select private.add_category('عقارات تانية',       'Other Real Estate',      'Real Estate', 'home',       8);

-- More under Vehicles
select private.add_category('عربيات للإيجار',     'Cars for Rent',          'Vehicles', 'key',   5, true);
select private.add_category('نقل وتريلات',        'Trucks & Trailers',      'Vehicles', 'truck', 6);

-- Jobs
select private.add_category('وظائف',              'Jobs',                   null,   'work',   12);
select private.add_category('مطلوب موظفين',       'Hiring',                 'Jobs', 'work',   1);
select private.add_category('باحث عن عمل',        'Looking for Work',       'Jobs', 'person', 2);

-- Services
select private.add_category('خدمات',              'Services',               null,       'services', 13);
select private.add_category('صيانة وتصليح',       'Repair & Maintenance',   'Services', 'repair',   1);
select private.add_category('نقل عفش',            'Moving',                 'Services', 'truck',    2);
select private.add_category('تنظيف',              'Cleaning',               'Services', 'cleaning', 3);
select private.add_category('دروس ومدرسين',       'Tutoring',               'Services', 'school',   4);
select private.add_category('تصميم وبرمجة',       'Design & Programming',   'Services', 'code',     5);
select private.add_category('مناسبات وأفراح',     'Events & Weddings',      'Services', 'event',    6);
select private.add_category('خدمات تانية',        'Other Services',         'Services', 'services', 7);

-- Pets
select private.add_category('حيوانات أليفة',      'Pets',                   null,   'pets', 14);
select private.add_category('قطط',                'Cats',                   'Pets', 'pets', 1);
select private.add_category('كلاب',               'Dogs',                   'Pets', 'pets', 2);
select private.add_category('طيور',               'Birds',                  'Pets', 'bird', 3);
select private.add_category('مستلزمات حيوانات',   'Pet Supplies',           'Pets', 'bag',  4);

-- Books & Hobbies
select private.add_category('كتب وهوايات',        'Books & Hobbies',        null,              'book',  15);
select private.add_category('كتب',               'Books',                  'Books & Hobbies', 'book',  1);
select private.add_category('آلات موسيقية',       'Musical Instruments',    'Books & Hobbies', 'music', 2);
select private.add_category('تحف ومقتنيات',       'Antiques & Collectibles','Books & Hobbies', 'decor', 3);
select private.add_category('تذاكر ورحلات',       'Tickets & Trips',        'Books & Hobbies', 'ticket',4);

-- Tools & Equipment
select private.add_category('معدات وأدوات',       'Tools & Equipment',      null,                'tools', 16);
select private.add_category('عدد وأدوات',         'Hand & Power Tools',     'Tools & Equipment', 'tools', 1);
select private.add_category('معدات بناء',         'Construction Equipment', 'Tools & Equipment', 'construction', 2);
select private.add_category('معدات مطاعم وكافيهات','Restaurant Equipment',  'Tools & Equipment', 'restaurant', 3);
select private.add_category('معدات طبية',         'Medical Equipment',      'Tools & Equipment', 'medical', 4);

-- Order of the main categories on the home page
update public.categories c set sort = v.sort
from (values ('Vehicles',1), ('Real Estate',2), ('Mobiles & Electronics',3), ('Beauty & Personal Care',4),
             ('Home Appliances',5), ('Furniture & Home',6), ('Fashion',7), ('Kids & Baby',8),
             ('Crochet & Handmade',9), ('Sports & Fitness',10), ('Pets',11), ('Jobs',12),
             ('Services',13), ('Books & Hobbies',14), ('Tools & Equipment',15), ('Other',99)) as v(name, sort)
where c.name_en = v.name and c.parent_id is null;
