-- 036: rides (مشاوير): people going somewhere offer free seats and share fuel, or ask for a lift.
-- They are ads in their own section; the route, times, repeat days and seats live in listings.attrs.
select private.add_category('مشاوير وتوصيل',                'Rides & Carpool',     null,              'commute', 3);
select private.add_category('رايح مشوار ومعايا مكان',        'Offering a Ride',     'Rides & Carpool', 'commute', 1);
select private.add_category('محتاج توصيلة',                 'Need a Ride',         'Rides & Carpool', 'hail',    2);
select private.add_category('مسافر وأقدر أوصّل حاجة معايا', 'Send with a Traveler', 'Rides & Carpool', 'parcel',  3);
