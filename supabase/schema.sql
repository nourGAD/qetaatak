-- =====================================================================
-- قطعتك / Qetaatak — Supabase database schema
-- Run this whole file once in: Supabase Dashboard → SQL Editor → New query
-- =====================================================================

create extension if not exists pg_trgm;

-- ---------- Tables ----------------------------------------------------

create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  name        text,
  phone       text,
  city        text,               -- governorate key, e.g. 'cairo'
  avatar_url  text,
  created_at  timestamptz not null default now()
);

create table public.car_makes (
  id       serial primary key,
  name_ar  text not null,
  name_en  text not null
);

create table public.car_models (
  id       serial primary key,
  make_id  int not null references public.car_makes(id) on delete cascade,
  name     text not null
);

create table public.categories (
  id       serial primary key,
  name_ar  text not null,
  name_en  text not null
);

create table public.listings (
  id           bigserial primary key,
  seller_id    uuid not null references public.profiles(id) on delete cascade,
  title        text not null check (char_length(title) between 3 and 120),
  description  text,
  category_id  int references public.categories(id),
  make_id      int references public.car_makes(id),
  model_id     int references public.car_models(id),
  year_from    int,
  year_to      int,
  condition    text not null check (condition in ('new', 'used')),
  price        numeric(12,2) not null check (price >= 0),
  governorate  text,
  status       text not null default 'active' check (status in ('active', 'sold')),
  created_at   timestamptz not null default now()
);

create index listings_feed_idx     on public.listings (status, created_at desc);
create index listings_category_idx on public.listings (category_id);
create index listings_make_idx     on public.listings (make_id, model_id);
create index listings_title_trgm   on public.listings using gin (title gin_trgm_ops);
create index listings_desc_trgm    on public.listings using gin (description gin_trgm_ops);

create table public.listing_images (
  id          bigserial primary key,
  listing_id  bigint not null references public.listings(id) on delete cascade,
  url         text not null,
  sort_order  int not null default 0
);
create index on public.listing_images (listing_id);

create table public.favorites (
  user_id     uuid not null references public.profiles(id) on delete cascade,
  listing_id  bigint not null references public.listings(id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (user_id, listing_id)
);

create table public.conversations (
  id               bigserial primary key,
  listing_id       bigint not null references public.listings(id) on delete cascade,
  buyer_id         uuid not null references public.profiles(id) on delete cascade,
  seller_id        uuid not null references public.profiles(id) on delete cascade,
  last_message_at  timestamptz not null default now(),
  created_at       timestamptz not null default now(),
  unique (listing_id, buyer_id),
  check (buyer_id <> seller_id)
);

create table public.messages (
  id               bigserial primary key,
  conversation_id  bigint not null references public.conversations(id) on delete cascade,
  sender_id        uuid not null references public.profiles(id) on delete cascade,
  body             text not null check (char_length(body) between 1 and 2000),
  created_at       timestamptz not null default now()
);
create index on public.messages (conversation_id, created_at);

create table public.reports (
  id           bigserial primary key,
  listing_id   bigint not null references public.listings(id) on delete cascade,
  reporter_id  uuid not null references public.profiles(id) on delete cascade,
  reason       text,
  created_at   timestamptz not null default now(),
  unique (listing_id, reporter_id)
);

-- ---------- Triggers --------------------------------------------------

-- Create a profile automatically when someone signs up
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, name, avatar_url)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name',
             new.raw_user_meta_data->>'name',
             split_part(new.email, '@', 1)),
    new.raw_user_meta_data->>'avatar_url'
  );
  return new;
end; $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Keep conversations sorted by latest message
create or replace function public.bump_conversation()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.conversations set last_message_at = new.created_at
  where id = new.conversation_id;
  return new;
end; $$;

create trigger on_message_insert
  after insert on public.messages
  for each row execute function public.bump_conversation();

-- ---------- Row Level Security ----------------------------------------

alter table public.profiles       enable row level security;
alter table public.car_makes      enable row level security;
alter table public.car_models     enable row level security;
alter table public.categories     enable row level security;
alter table public.listings       enable row level security;
alter table public.listing_images enable row level security;
alter table public.favorites      enable row level security;
alter table public.conversations  enable row level security;
alter table public.messages       enable row level security;
alter table public.reports        enable row level security;

-- profiles
create policy "profiles readable"  on public.profiles for select using (true);
create policy "profiles update own" on public.profiles for update
  using (auth.uid() = id) with check (auth.uid() = id);

-- lookups (read-only for everyone)
create policy "makes readable"      on public.car_makes  for select using (true);
create policy "models readable"     on public.car_models for select using (true);
create policy "categories readable" on public.categories for select using (true);

-- listings
-- Sold listings stay viewable (shown with a "Sold" badge); the feed filters them out.
create policy "listings readable" on public.listings for select using (true);
create policy "listings insert own" on public.listings for insert
  with check (seller_id = auth.uid());
create policy "listings update own" on public.listings for update
  using (seller_id = auth.uid()) with check (seller_id = auth.uid());
create policy "listings delete own" on public.listings for delete
  using (seller_id = auth.uid());

-- listing images
create policy "images readable" on public.listing_images for select using (true);
create policy "images insert own" on public.listing_images for insert
  with check (exists (select 1 from public.listings l
                      where l.id = listing_id and l.seller_id = auth.uid()));
create policy "images delete own" on public.listing_images for delete
  using (exists (select 1 from public.listings l
                 where l.id = listing_id and l.seller_id = auth.uid()));

-- favorites
create policy "favorites own" on public.favorites for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- conversations
create policy "conversations participants" on public.conversations for select
  using (auth.uid() in (buyer_id, seller_id));
create policy "conversations start as buyer" on public.conversations for insert
  with check (buyer_id = auth.uid()
              and seller_id = (select l.seller_id from public.listings l where l.id = listing_id));

-- messages
create policy "messages participants read" on public.messages for select
  using (exists (select 1 from public.conversations c
                 where c.id = conversation_id and auth.uid() in (c.buyer_id, c.seller_id)));
create policy "messages participants send" on public.messages for insert
  with check (sender_id = auth.uid()
              and exists (select 1 from public.conversations c
                          where c.id = conversation_id and auth.uid() in (c.buyer_id, c.seller_id)));

-- reports
create policy "reports insert own" on public.reports for insert
  with check (reporter_id = auth.uid());

-- ---------- Realtime (live chat) --------------------------------------
alter publication supabase_realtime add table public.messages;

-- ---------- Storage (listing photos) ----------------------------------
insert into storage.buckets (id, name, public)
values ('listing-images', 'listing-images', true)
on conflict (id) do nothing;

create policy "listing images upload own folder" on storage.objects for insert
  to authenticated
  with check (bucket_id = 'listing-images'
              and (storage.foldername(name))[1] = auth.uid()::text);

create policy "listing images delete own folder" on storage.objects for delete
  to authenticated
  using (bucket_id = 'listing-images'
         and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------- Seed data -------------------------------------------------

insert into public.categories (name_ar, name_en) values
  ('موتور', 'Engine'),
  ('فتيس', 'Transmission'),
  ('عفشة', 'Suspension'),
  ('فرامل', 'Brakes'),
  ('كهرباء', 'Electrical'),
  ('تكييف وتبريد', 'A/C & Cooling'),
  ('صاج وبودي', 'Body Parts'),
  ('فوانيس وإضاءة', 'Lights'),
  ('فلاتر وزيوت', 'Filters & Oils'),
  ('كاوتش وجنوط', 'Tires & Rims'),
  ('فرش داخلي', 'Interior'),
  ('إكسسوارات', 'Accessories');

insert into public.car_makes (name_ar, name_en) values
  ('هيونداي', 'Hyundai'), ('كيا', 'Kia'), ('تويوتا', 'Toyota'), ('نيسان', 'Nissan'),
  ('شيفروليه', 'Chevrolet'), ('ميتسوبيشي', 'Mitsubishi'), ('رينو', 'Renault'),
  ('بيجو', 'Peugeot'), ('فيات', 'Fiat'), ('سكودا', 'Skoda'), ('أوبل', 'Opel'),
  ('فولكس فاجن', 'Volkswagen'), ('سيات', 'Seat'), ('بي إم دبليو', 'BMW'),
  ('مرسيدس', 'Mercedes-Benz'), ('سوزوكي', 'Suzuki'), ('شيري', 'Chery'), ('إم جي', 'MG'),
  ('دايو', 'Daewoo'), ('لادا', 'Lada'), ('هوندا', 'Honda'), ('مازدا', 'Mazda'),
  ('ستروين', 'Citroen'), ('جيب', 'Jeep'), ('فورد', 'Ford'), ('بي واي دي', 'BYD'), ('جيلي', 'Geely');

insert into public.car_models (make_id, name)
select m.id, x.model from public.car_makes m
join (values
  ('Hyundai', 'Verna'), ('Hyundai', 'Accent'), ('Hyundai', 'Elantra'), ('Hyundai', 'Tucson'), ('Hyundai', 'i10'), ('Hyundai', 'Creta'),
  ('Kia', 'Cerato'), ('Kia', 'Rio'), ('Kia', 'Picanto'), ('Kia', 'Sportage'), ('Kia', 'Pegas'),
  ('Toyota', 'Corolla'), ('Toyota', 'Yaris'), ('Toyota', 'Camry'), ('Toyota', 'Fortuner'), ('Toyota', 'Hilux'),
  ('Nissan', 'Sunny'), ('Nissan', 'Sentra'), ('Nissan', 'Qashqai'), ('Nissan', 'Juke'),
  ('Chevrolet', 'Optra'), ('Chevrolet', 'Aveo'), ('Chevrolet', 'Lanos'), ('Chevrolet', 'Cruze'),
  ('Mitsubishi', 'Lancer'), ('Mitsubishi', 'Attrage'), ('Mitsubishi', 'Pajero'),
  ('Renault', 'Logan'), ('Renault', 'Sandero'), ('Renault', 'Duster'), ('Renault', 'Megane'),
  ('Peugeot', '301'), ('Peugeot', '308'), ('Peugeot', '2008'), ('Peugeot', '3008'),
  ('Fiat', '128'), ('Fiat', 'Tipo'), ('Fiat', 'Punto'),
  ('Skoda', 'Octavia'), ('Skoda', 'Fabia'), ('Skoda', 'Kodiaq'),
  ('Opel', 'Astra'), ('Opel', 'Corsa'), ('Opel', 'Insignia'),
  ('Volkswagen', 'Passat'), ('Volkswagen', 'Golf'), ('Volkswagen', 'Jetta'),
  ('BMW', '3 Series'), ('BMW', '5 Series'), ('BMW', 'X5'),
  ('Mercedes-Benz', 'C-Class'), ('Mercedes-Benz', 'E-Class'),
  ('Suzuki', 'Swift'), ('Suzuki', 'Alto'), ('Suzuki', 'Dzire'),
  ('Chery', 'Tiggo 7'), ('Chery', 'Arrizo 5'),
  ('MG', 'MG5'), ('MG', 'ZS'), ('MG', 'RX5'),
  ('Daewoo', 'Nubira'), ('Daewoo', 'Lanos'),
  ('Lada', 'Granta'), ('Lada', '2107'),
  ('Honda', 'Civic'), ('Honda', 'City'),
  ('Mazda', '3'), ('Mazda', '6')
) as x(make, model) on m.name_en = x.make;
