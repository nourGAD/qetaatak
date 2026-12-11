-- 039: Pet Care (someone looks after your pets while you travel) and Help Nearby (small jobs and help in your area).
-- Both hold offers and requests; the app shows them with an "in my area" filter and no store search.
select private.add_category('رعاية الحيوانات',                     'Pet Care',             null,       'pets',     6);
select private.add_category('محتاج حد ياخد باله من حيواني',        'Need a Pet Sitter',    'Pet Care', 'sos',      1);
select private.add_category('زيارة وأكل في البيت وأنت مسافر',      'Pet Sitting at Home',  'Pet Care', 'pets',     2);
select private.add_category('استضافة الحيوان عندي',                'Pet Boarding',         'Pet Care', 'home',     3);
select private.add_category('تمشية كلاب',                          'Dog Walking',          'Pet Care', 'walk',     4);
select private.add_category('جرومينج وتنظيف',                      'Pet Grooming',         'Pet Care', 'grooming', 5);
select private.add_category('دكتور بيطري زيارة منزلية',            'Vet Home Visits',      'Pet Care', 'vet',      6);
select private.add_category('توصيل الحيوانات',                     'Pet Transport',        'Pet Care', 'commute',  7);
select private.add_category('تدريب الحيوانات',                     'Pet Training',         'Pet Care', 'school',   8);

select private.add_category('ساعدني في منطقتي',                    'Help Nearby',          null,          'handyman', 7);
select private.add_category('محتاج مساعدة',                        'Ask for Help',         'Help Nearby', 'sos',      1);
select private.add_category('تصليح أجهزة في البيت',                'Home Appliance Repair','Help Nearby', 'repair',   2);
select private.add_category('تركيب وتعليق (براويز، ستاير، رفوف، شاشات)', 'Installs & Mounting', 'Help Nearby', 'drill', 3);
select private.add_category('جنينة وزرع وسقي',                     'Garden & Watering',    'Help Nearby', 'yard',     4);
select private.add_category('مساعدة كبار السن',                    'Help for Elderly',     'Help Nearby', 'elderly',  5);
select private.add_category('خلي بالك من البيت وأنا مسافر',        'House Sitting',        'Help Nearby', 'home',     6);
select private.add_category('مشاوير وطلبات',                       'Errands & Shopping',   'Help Nearby', 'shopping_cart', 7);
select private.add_category('غسيل عربيات في مكانك',                'Car Wash at Your Place','Help Nearby','carwash',  8);
select private.add_category('شغلانات صغيرة تانية',                 'Other Small Jobs',     'Help Nearby', 'handyman', 9);
