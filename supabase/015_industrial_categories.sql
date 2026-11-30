-- =====================================================================
-- قطعتك — migration 015: electrical, building materials, industrial
-- machinery, raw materials (+ a few more). Safe to run twice.
-- =====================================================================

-- Electrical
select private.add_category('كهرباء',                  'Electrical Supplies',    null,                  'bolt',       25);
select private.add_category('مواتير كهربا',            'Electric Motors',        'Electrical Supplies', 'motor',      1);
select private.add_category('طلمبات مياه',             'Water Pumps',            'Electrical Supplies', 'pump',       2);
select private.add_category('كابلات وأسلاك',           'Cables & Wires',         'Electrical Supplies', 'cable',      3);
select private.add_category('لوحات وقواطع',            'Panels & Breakers',      'Electrical Supplies', 'panel',      4);
select private.add_category('مولدات كهربا',            'Generators',             'Electrical Supplies', 'generator',  5);
select private.add_category('محولات ومنظمات وUPS',     'Transformers & UPS',     'Electrical Supplies', 'battery',    6);
select private.add_category('إضاءة ولمبات',            'Lighting',               'Electrical Supplies', 'lamp',       7);
select private.add_category('أفياش ومفاتيح',           'Switches & Sockets',     'Electrical Supplies', 'outlet',     8);

-- Building materials
select private.add_category('مواد بناء',               'Construction Materials', null,                     'construction', 26);
select private.add_category('أسمنت',                   'Cement',                 'Construction Materials', 'construction', 1);
select private.add_category('حديد تسليح',              'Rebar & Steel',          'Construction Materials', 'steel',        2);
select private.add_category('طوب وبلوكات',             'Bricks & Blocks',        'Construction Materials', 'bricks',       3);
select private.add_category('رمل وزلط',                'Sand & Gravel',          'Construction Materials', 'landscape',    4);
select private.add_category('خشب',                     'Wood & Timber',          'Construction Materials', 'wood',         5);
select private.add_category('عوازل',                   'Insulation',             'Construction Materials', 'layers',       6);
select private.add_category('رخام وجرانيت',            'Marble & Granite',       'Construction Materials', 'grid',         7);
select private.add_category('معدات بناء وسقالات',      'Construction Equipment', 'Construction Materials', 'tractor',      8);

-- Industrial machinery
select private.add_category('مكن صناعي',               'Industrial Machinery',   null,                   'factory',   27);
select private.add_category('مكن خياطة وتريكو',        'Sewing & Knitting Machines','Industrial Machinery','sewing',  1);
select private.add_category('مكن تشغيل معادن وCNC',    'Metalworking & CNC',     'Industrial Machinery', 'precision', 2);
select private.add_category('مكن نجارة',               'Woodworking Machines',   'Industrial Machinery', 'carpenter', 3);
select private.add_category('مكن تعبئة وتغليف',        'Packaging Machines',     'Industrial Machinery', 'inventory', 4);
select private.add_category('مكن طباعة',               'Printing Machines',      'Industrial Machinery', 'print',     5);
select private.add_category('مكن بلاستيك',             'Plastic Machines',       'Industrial Machinery', 'factory',   6);
select private.add_category('معدات مطاعم وكافيهات',    'Restaurant Equipment',   'Industrial Machinery', 'restaurant',7);
select private.add_category('كمبروسرات ومعدات هواء',   'Compressors',            'Industrial Machinery', 'air',       8);
select private.add_category('ونش وكلارك',              'Forklifts & Cranes',     'Industrial Machinery', 'forklift',  9);

-- Raw materials
select private.add_category('مواد خام',                'Raw Materials',          null,            'raw',       28);
select private.add_category('بلاستيك وبولي',           'Plastics & Polymers',    'Raw Materials', 'raw',       1);
select private.add_category('معادن وخردة',             'Metals & Scrap',         'Raw Materials', 'steel',     2);
select private.add_category('أقمشة وخيوط',             'Fabrics & Yarn',         'Raw Materials', 'sewing',    3);
select private.add_category('كيماويات',                'Chemicals',              'Raw Materials', 'science',   4);
select private.add_category('ورق وكرتون',              'Paper & Cardboard',      'Raw Materials', 'inventory', 5);
select private.add_category('خامات غذائية',            'Food Raw Materials',     'Raw Materials', 'grass',     6);

-- A few more
select private.add_category('آلات موسيقية',            'Musical Instruments',    'Books & Hobbies',      'music',   9);
select private.add_category('كاميرات مراقبة وأمن',     'Security Cameras',       'Mobiles & Electronics','camera',  13);
select private.add_category('قطع موتوسيكلات',          'Motorcycle Parts',       'Vehicles',             'two_wheeler', 9);

update public.categories c set sort = v.sort
from (values ('Electrical Supplies', 12), ('Construction Materials', 12), ('Industrial Machinery', 19), ('Raw Materials', 19))
  as v(name, sort)
where c.name_en = v.name and c.parent_id is null;

select 'ok' as migration_015;
