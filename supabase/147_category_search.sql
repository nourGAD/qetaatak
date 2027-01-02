-- Category search: a keywords column (other words people type), plus new Gym, Plumbing and Electronics sections.
-- Safe to run again.

alter table public.categories add column if not exists keywords text not null default '';

-- Gym: the sports section says "gym" and gets gym-specific sub-sections.
update public.categories set name_ar = 'رياضة وجيم', name_en = 'Sports & Fitness'
 where name_en = 'Sports & Fitness' and parent_id is null and name_ar <> 'رياضة وجيم';
select private.add_category('أوزان ودامبلز',       'Weights & Dumbbells',   'Sports & Fitness', 'fitness', 5);

-- Coaches and gyms advertise their training (who they are, what they teach, how to join). The app treats this
-- branch like a service: no new/used, price = subscription, video allowed.
select private.add_category('تمارين واشتراكات (جيم وكابتن)', 'Sports Training', 'Sports & Fitness', 'fitness', 0);
select private.add_category('اشتراكات جيم',        'Gym Memberships',       'Sports Training', 'fitness', 1);
select private.add_category('كيك بوكس',            'Kickboxing',            'Sports Training', 'sports',  2);
select private.add_category('بوكس',                'Boxing',                'Sports Training', 'sports',  3);
select private.add_category('كونغ فو',             'Kung Fu',               'Sports Training', 'sports',  4);
select private.add_category('تايكوندو',            'Taekwondo',             'Sports Training', 'sports',  5);
select private.add_category('كاراتيه',             'Karate',                'Sports Training', 'sports',  6);
select private.add_category('مدرب شخصي',           'Personal Trainers',     'Sports Training', 'fitness', 7);
select private.add_category('سباحة',               'Swimming',              'Sports Training', 'sports',  8);
select private.add_category('أكاديميات كورة',      'Football Academies',    'Sports Training', 'sports',  9);
select private.add_category('تمارين تانية',        'Other Training',        'Sports Training', 'sports',  10);
select private.add_category('مكملات غذائية',       'Supplements',           'Sports & Fitness', 'fitness', 6);
select private.add_category('لبس رياضي',           'Sportswear',            'Sports & Fitness', 'sports',  7);

-- Plumbing: its own main section next to Building & Finishing, plus plumbers under Services.
select private.add_category('سباكة',               'Plumbing',              null,       'plumbing',
       coalesce((select sort from public.categories where name_en = 'Building & Finishing' and parent_id is null limit 1), 16));
select private.add_category('مواسير ووصلات',        'Pipes & Fittings',      'Plumbing', 'plumbing', 1);
select private.add_category('خلاطات وحنفيات',       'Mixers & Taps',         'Plumbing', 'plumbing', 2);
select private.add_category('أطقم حمامات',          'Bathroom Sets',         'Plumbing', 'plumbing', 3);
select private.add_category('سخانات',               'Water Heaters',         'Plumbing', 'plumbing', 4);
select private.add_category('مواتير وطلمبات مياه',  'Water Pumps',           'Plumbing', 'pump',     5);
select private.add_category('فلاتر مياه',           'Water Filters',         'Plumbing', 'pump',     6);
select private.add_category('أدوات سباكة تانية',    'Other Plumbing',        'Plumbing', 'plumbing', 7);
select private.add_category('سباكين',               'Plumbers',              'Services', 'plumbing', 8);

-- Electronics: more room inside "Mobiles & Electronics" (kept as one section so ads aren't split in two).
select private.add_category('ريسيفرات ودش',         'Receivers & Satellite', 'Mobiles & Electronics', 'tv',      20);
select private.add_category('إلكترونيات تانية',     'Other Electronics',     'Mobiles & Electronics', 'devices', 99);

-- Words people type for each section (Arabic spellings, Franco, English). Matched after folding أ/ا, ة/ه, ى/ي.
update public.categories c set keywords = v.k
  from (values
    ('Vehicles',               'عربيه عربيات سياره سيارات ملاكي موتور car cars auto'),
    ('Mobiles & Electronics',  'الكترونيات الكترونيه اليكترونيات موبايل موبيل تليفون جوال ايفون سامسونج شاومي اوبو لابتوب كمبيوتر electronics mobile phone iphone samsung'),
    ('Mobile Phones',          'موبايل موبيل تليفون جوال هاتف ايفون سامسونج شاومي ريدمي اوبو ريلمي هواوي iphone samsung xiaomi oppo'),
    ('Laptops & Computers',    'لابتوب لاب توب كمبيوتر كومبيوتر بي سي ديل اتش بي لينوفو ماك laptop pc dell hp lenovo macbook'),
    ('TVs & Screens',          'تليفزيون تلفزيون تلفاز شاشه شاشات سمارت tv screen smart'),
    ('Video Games',            'بلايستيشن بلاي ستيشن اكس بوكس العاب ps4 ps5 playstation xbox nintendo'),
    ('Receivers & Satellite',  'ريسيفر رسيفر دش ستالايت receiver satellite'),
    ('Robotics & Electronics', 'اردوينو اردينو روبوت قطع الكترونيه مكونات arduino raspberry'),
    ('Home Appliances',        'اجهزه كهربائيه ثلاجه غساله تكييف بوتاجاز ميكروويف مروحه appliances'),
    ('Air Conditioners',       'تكييف تكيف مكيف سبليت كاريير شارب ac'),
    ('Furniture & Home',       'اثاث عفش موبيليا كنبه انتريه سرير دولاب سفره نيش furniture'),
    ('Fashion',                'هدوم لبس ملابس فساتين جزم شنط fashion clothes'),
    ('Kids & Baby',            'اطفال بيبي عيال لعب عربيه اطفال kids baby'),
    ('Sports & Fitness',       'جيم جم رياضه رياضيه لياقه تمارين كمال اجسام مشايه عجله gym fitness sport'),
    ('Fitness Equipment',      'جيم جم مشايه تريدميل اجهزه رياضيه عجله ثابته treadmill gym'),
    ('Sports Training',        'تمرين تمارين تدريب مدرب كابتن اكاديميه اشتراك جيم جم قتال دفاع عن النفس training coach'),
    ('Gym Memberships',        'اشتراك جيم جم نادي صاله رياضيه كابتن مدرب كمال اجسام فيتنس gym membership'),
    ('Kickboxing',             'كيك بوكس كيك بوكسينج كك kickboxing kick boxing'),
    ('Boxing',                 'بوكس بوكسينج ملاكمه boxing'),
    ('Kung Fu',                'كونغ فو كونج فو كنغ فو جونجفو كونغفو kung fu kungfu'),
    ('Taekwondo',              'تايكوندو تايكوندوا تيكوندو تكواندو taekwondo'),
    ('Karate',                 'كاراتيه كاراتي كارتيه karate'),
    ('Personal Trainers',      'مدرب شخصي كابتن برايفت كوتش تخسيس personal trainer coach'),
    ('Swimming',               'سباحه سباحة حمام سباحه بيسين swimming'),
    ('Football Academies',     'كوره كرة قدم اكاديميه ناشئين football academy'),
    ('Other Training',         'جودو جوجيتسو مواي تاي ام ام ايه MMA يوجا زومبا جمباز تنس اسكواش'),
    ('Weights & Dumbbells',    'اوزان دمبل دامبل دامبلز بار طارات حديد ويتات dumbbell weights'),
    ('Supplements',            'مكملات بروتين واي كرياتين امينو protein whey creatine'),
    ('Sportswear',             'لبس رياضي ترنج تيشرت رياضي كوتشي sportswear'),
    ('Plumbing',               'سباكه سباك مواسير حنفيه خلاط حمام بانيو حوض قاعده سخان موتور مياه فلتر plumbing'),
    ('Pipes & Fittings',       'مواسير ماسوره بي بي ار بولي بروبلين وصلات كوع جلب محابس محبس ppr pipes'),
    ('Mixers & Taps',          'خلاط خلاطات حنفيه حنفيات دش شطاف mixer tap'),
    ('Bathroom Sets',          'طقم حمام قاعده حوض بانيو كابينه شاور مرحاض اطقم صحيه'),
    ('Water Heaters',          'سخان سخانات غاز كهرباء اوليمبيك heater'),
    ('Water Pumps',            'موتور مياه طلمبه رافع مياه ماتور pump'),
    ('Water Filters',          'فلتر فلاتر مياه تنقيه filter'),
    ('Bathroom & Plumbing',    'ادوات صحيه سباكه حمام خلاط قاعده حوض'),
    ('Plumbers',               'سباك سباكين سباكه صنايعي تسليك تصليح مواسير plumber'),
    ('Craftsmen',              'صنايعي سباك كهربائي نجار نقاش محارة فني'),
    ('Repair & Maintenance',   'صيانه تصليح فني اصلاح repair'),
    ('Real Estate',            'عقارات شقه شقق فيلا ارض محل ايجار تمليك apartment'),
    ('Jobs',                   'شغل وظيفه وظايف عمل job jobs'),
    ('Services',               'خدمات خدمه صنايعي فني services'),
    ('Pets',                   'حيوانات قطط كلاب عصافير pets'),
    ('Beauty & Personal Care', 'تجميل ميكب ميك اب برفان عطر بشره شعر beauty'),
    ('Watches & Jewelry',      'ساعات ساعه دهب ذهب فضه مجوهرات watch gold'),
    ('Building & Finishing',   'تشطيب تشطيبات سيراميك بورسلين دهانات محاره'),
    ('Electrical Supplies',    'كهرباء كابلات سلك مفاتيح لمبات'),
    ('Homemade Food',          'اكل بيتي طبخ حلويات food'),
    ('Education & Courses',    'كورس كورسات دروس مدرس تعليم course')
  ) as v(en, k)
 where c.name_en = v.en;

select json_build_object(
  'plumbing', (select json_agg(name_ar order by sort) from public.categories where parent_id = (select id from public.categories where name_en = 'Plumbing' and parent_id is null)),
  'sports', (select json_agg(name_ar order by sort) from public.categories where parent_id = (select id from public.categories where name_en = 'Sports & Fitness' and parent_id is null)),
  'training', (select json_agg(name_ar order by sort) from public.categories where parent_id = (select id from public.categories where name_en = 'Sports Training')),
  'with_keywords', (select count(*) from public.categories where keywords <> '')) as result;
