-- =====================================================================
-- قطعتك — useful admin queries
-- Paste any block into Supabase → SQL Editor and press Run.
-- (The SQL editor runs as admin, so it sees everything.)
-- =====================================================================

-- 1) Overview: users, active users, listings, alerts
select
  (select count(*) from auth.users)                                              as total_users,
  (select count(*) from auth.users where created_at > now() - interval '7 days') as new_users_7d,
  (select count(*) from public.profiles where last_seen_at > now() - interval '1 day')  as active_today,
  (select count(*) from public.profiles where last_seen_at > now() - interval '7 days') as active_7d,
  (select count(*) from public.listings where status = 'active') as active_listings,
  (select count(*) from public.listings where status = 'sold')   as sold_listings,
  (select count(*) from public.saved_searches)                   as alerts,
  (select count(*) from public.messages)                         as messages;

-- 2) All users: email, sign-up method, when they joined, last time they opened the app
select u.email,
       p.name,
       p.phone,
       u.raw_app_meta_data->>'provider' as signed_up_with,   -- email / google
       u.created_at                     as joined,
       p.last_seen_at                   as last_opened_app,
       (select count(*) from public.listings l where l.seller_id = u.id) as listings
from auth.users u
left join public.profiles p on p.id = u.id
order by u.created_at desc;

-- 3) Sign-ups per day (last 30 days)
select date(created_at) as day, count(*) as signups
from auth.users
where created_at > now() - interval '30 days'
group by 1 order by 1 desc;

-- 4) Sign-ups by method (email vs google)
select raw_app_meta_data->>'provider' as provider, count(*)
from auth.users group by 1 order by 2 desc;

-- 5) Listings per category
select c.name_ar, c.name_en, count(l.id) as listings
from public.categories c
left join public.listings l on l.category_id = c.id and l.status = 'active'
group by c.id order by listings desc;

-- 6) Most wanted parts (what people set alerts for, but maybe isn't posted yet)
select coalesce(s.query, '') as searched_for, m.name_en as make, mo.name as model, count(*) as people
from public.saved_searches s
left join public.car_makes m  on m.id  = s.make_id
left join public.car_models mo on mo.id = s.model_id
group by 1, 2, 3 order by people desc limit 50;

-- 7) Reported listings to review
select r.created_at, r.reason, l.id as listing_id, l.title, l.status, u.email as reported_by
from public.reports r
join public.listings l on l.id = r.listing_id
join auth.users u on u.id = r.reporter_id
order by r.created_at desc;

-- 8) Take down a listing (replace 123 with the listing id)
-- delete from public.listings where id = 123;

-- 9) Email log: were the notification calls sent? (last 50)
select id, status_code, created, left(content::text, 200) as response
from net._http_response order by created desc limit 50;
