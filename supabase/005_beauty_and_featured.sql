-- =====================================================================
-- قطعتك — migration 005
--   1) New main category: عناية وجمال (Beauty & Personal Care)
--   2) Featured listings (إعلان مميز): sellers request it in the app, you
--      collect payment (InstaPay / Vodafone Cash...) and activate it here.
-- Run once in Supabase → SQL Editor, after 004.
-- =====================================================================

-- ---------- 1) Beauty & Personal Care ---------------------------------

select private.add_category('عناية وجمال',     'Beauty & Personal Care', null,                     'beauty',    3);
select private.add_category('عناية بالبشرة',   'Skincare',               'Beauty & Personal Care', 'skincare',  1);
select private.add_category('عناية بالشعر',    'Haircare',               'Beauty & Personal Care', 'haircare',  2);
select private.add_category('مكياج',           'Makeup',                 'Beauty & Personal Care', 'makeup',    3);
select private.add_category('برفانات',         'Fragrances',             'Beauty & Personal Care', 'perfume',   4);
select private.add_category('عناية شخصية',     'Personal Care',          'Beauty & Personal Care', 'personal',  5);
select private.add_category('أجهزة تجميل',     'Beauty Devices',         'Beauty & Personal Care', 'device',    6);

-- Keep the main categories in a sensible order.
update public.categories set sort = 4 where name_en = 'Home Appliances'    and parent_id is null;
update public.categories set sort = 5 where name_en = 'Furniture & Home'   and parent_id is null;
update public.categories set sort = 6 where name_en = 'Crochet & Handmade' and parent_id is null;
update public.categories set sort = 7 where name_en = 'Fashion'            and parent_id is null;
update public.categories set sort = 8 where name_en = 'Kids & Baby'        and parent_id is null;
update public.categories set sort = 9 where name_en = 'Sports & Fitness'   and parent_id is null;

-- ---------- 2) Featured listings -------------------------------------

alter table public.listings add column if not exists featured_until timestamptz;
create index if not exists listings_featured_idx on public.listings (featured_until)
  where featured_until is not null;

-- Sellers must not be able to feature their own listings for free:
-- they may write every column EXCEPT featured_until.
revoke insert, update on public.listings from anon, authenticated;
grant insert (seller_id, title, description, category_id, make_id, model_id, year_from, year_to,
              condition, price, governorate, status)
  on public.listings to authenticated;
grant update (title, description, category_id, make_id, model_id, year_from, year_to,
              condition, price, governorate, status)
  on public.listings to authenticated;
grant usage, select on sequence public.listings_id_seq to authenticated;

create table if not exists public.feature_requests (
  id          bigserial primary key,
  listing_id  bigint not null references public.listings(id) on delete cascade,
  user_id     uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  days        int not null check (days in (7, 30)),
  status      text not null default 'pending' check (status in ('pending', 'active', 'rejected')),
  created_at  timestamptz not null default now()
);
alter table public.feature_requests enable row level security;
drop policy if exists "feature requests own insert" on public.feature_requests;
create policy "feature requests own insert" on public.feature_requests for insert
  with check (user_id = auth.uid()
              and exists (select 1 from public.listings l where l.id = listing_id and l.seller_id = auth.uid()));
drop policy if exists "feature requests own read" on public.feature_requests;
create policy "feature requests own read" on public.feature_requests for select
  using (user_id = auth.uid());

-- Email you (the admin) when someone asks to feature a listing.
create or replace function private.on_feature_request()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform private.call_notify(jsonb_build_object('type', 'feature_request', 'request_id', new.id));
  return new;
end; $$;
drop trigger if exists notify_feature_request on public.feature_requests;
create trigger notify_feature_request
  after insert on public.feature_requests
  for each row execute function private.on_feature_request();

-- Admin: activate a request after the seller pays.
--   select private.activate_feature(<request id>);
create or replace function private.activate_feature(p_request_id bigint)
returns text language plpgsql security definer set search_path = public as $$
declare
  r public.feature_requests;
begin
  select * into r from public.feature_requests where id = p_request_id;
  if r.id is null then return 'request not found'; end if;
  update public.listings
     set featured_until = greatest(coalesce(featured_until, now()), now()) + make_interval(days => r.days)
   where id = r.listing_id;
  update public.feature_requests set status = 'active' where id = p_request_id;
  return 'listing ' || r.listing_id || ' featured for ' || r.days || ' days';
end; $$;
