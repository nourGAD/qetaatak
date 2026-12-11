-- 038: outings & trips (travel companies post their trips; store search: Waffarha, GetYourGuide...)
-- and travel (flights, buses, trains, hotels) — the app's Travel screen compares on the booking sites.
select private.add_category('خروجات ورحلات',            'Trips & Outings',      null,              'beach', 4);
select private.add_category('رحلات يوم واحد',            'Day Trips',            'Trips & Outings', 'beach', 1);
select private.add_category('الساحل والعين السخنة',      'Sahel & Sokhna Trips', 'Trips & Outings', 'beach', 2);
select private.add_category('شرم والغردقة ودهب',         'Red Sea & Sinai Trips','Trips & Outings', 'beach', 3);
select private.add_category('أسوان والأقصر ونايل كروز',  'Nile Cruises & Upper Egypt', 'Trips & Outings', 'boat', 4);
select private.add_category('سفاري وكامبينج',            'Safari & Camping',     'Trips & Outings', 'tent',  5);
select private.add_category('أنشطة وألعاب',              'Activities & Fun',     'Trips & Outings', 'kart',  6);
select private.add_category('عمرة وحج',                  'Umrah & Hajj',         'Trips & Outings', 'mosque', 7);
select private.add_category('رحلات برة مصر',             'Trips Abroad',         'Trips & Outings', 'flight', 8);

select private.add_category('سفر وتذاكر',                'Travel & Tickets',     null,               'flight', 5);
select private.add_category('طيران',                     'Flights',              'Travel & Tickets', 'flight', 1);
select private.add_category('أتوبيسات وباصات',           'Bus Tickets',          'Travel & Tickets', 'bus',    2);
select private.add_category('قطارات',                    'Trains',               'Travel & Tickets', 'train',  3);
select private.add_category('فنادق وشاليهات للحجز',      'Hotels & Stays',       'Travel & Tickets', 'hotel',  4);
select private.add_category('عربيات بسواق ونقل رحلات',   'Private Transfers',    'Travel & Tickets', 'commute', 5);
