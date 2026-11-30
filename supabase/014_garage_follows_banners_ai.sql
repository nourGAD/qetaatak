-- =====================================================================
-- قطعتك — migration 014
--   My garage (cars) · follow sellers · home banners · AI listing helper
--   usage · price hints. Safe to run more than once.
-- =====================================================================

-- ---------- 1) My garage --------------------------------------------
create table if not exists public.user_cars (
  id         bigserial primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  make_id    int not null references public.car_makes(id),
  model_id   int references public.car_models(id),
  year       int check (year is null or year between 1950 and 2100),
  created_at timestamptz not null default now()
);
create index if not exists user_cars_user on public.user_cars (user_id);
create index if not exists user_cars_make on public.user_cars (make_id, model_id);
alter table public.user_cars enable row level security;
drop policy if exists "own cars" on public.user_cars;
create policy "own cars" on public.user_cars for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.user_cars to authenticated;
grant usage on sequence public.user_cars_id_seq to authenticated;

-- Listings that fit one of my cars (make, model if set, year inside the listing's year range).
create or replace function public.parts_for_my_cars(p_limit int default 30)
returns setof public.listings language sql stable security invoker set search_path = public as $$
  select l.* from public.listings l
   where l.status in ('active', 'reserved')
     and l.seller_id <> auth.uid()
     and exists (
       select 1 from public.user_cars c
        where c.user_id = auth.uid()
          and l.make_id = c.make_id
          and (c.model_id is null or l.model_id is null or l.model_id = c.model_id)
          and (c.year is null or l.year_from is null or c.year between l.year_from and coalesce(l.year_to, l.year_from)))
   order by l.bumped_at desc
   limit least(p_limit, 60);
$$;
grant execute on function public.parts_for_my_cars(int) to authenticated;

-- Who should hear about a new listing because it fits their car (used by the notify function).
create or replace function public.garage_matches(p_listing_id bigint)
returns table (user_id uuid) language sql stable security definer set search_path = public as $$
  select distinct c.user_id
    from public.listings l
    join public.user_cars c on c.make_id = l.make_id
   where l.id = p_listing_id and l.make_id is not null and c.user_id <> l.seller_id
     and (c.model_id is null or l.model_id is null or l.model_id = c.model_id)
     and (c.year is null or l.year_from is null or c.year between l.year_from and coalesce(l.year_to, l.year_from));
$$;
revoke execute on function public.garage_matches(bigint) from public, anon, authenticated;
grant execute on function public.garage_matches(bigint) to service_role;

-- ---------- 2) Follow sellers / stores -------------------------------
create table if not exists public.follows (
  follower_id uuid not null references public.profiles(id) on delete cascade,
  seller_id   uuid not null references public.profiles(id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (follower_id, seller_id),
  check (follower_id <> seller_id)
);
create index if not exists follows_seller on public.follows (seller_id);
alter table public.follows enable row level security;
drop policy if exists "follows own" on public.follows;
create policy "follows own" on public.follows for all using (follower_id = auth.uid()) with check (follower_id = auth.uid());
grant select, insert, delete on public.follows to authenticated;

alter table public.profiles add column if not exists followers int not null default 0;
grant select (followers) on public.profiles to anon, authenticated;

create or replace function private.count_followers()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.profiles set followers = (select count(*) from public.follows f where f.seller_id = coalesce(new.seller_id, old.seller_id))
   where id = coalesce(new.seller_id, old.seller_id);
  return null;
end; $$;
drop trigger if exists follows_count on public.follows;
create trigger follows_count after insert or delete on public.follows
  for each row execute function private.count_followers();

create or replace function public.follower_ids(p_seller uuid)
returns table (user_id uuid) language sql stable security definer set search_path = public as $$
  select follower_id from public.follows where seller_id = p_seller;
$$;
revoke execute on function public.follower_ids(uuid) from public, anon, authenticated;
grant execute on function public.follower_ids(uuid) to service_role;

-- ---------- 3) Home banners (paid ads managed by the admin) ----------
create table if not exists public.banners (
  id          bigserial primary key,
  title       text,
  image_url   text not null,
  link_type   text not null default 'none' check (link_type in ('none', 'url', 'listing', 'category', 'seller', 'whatsapp')),
  link_value  text,
  sort        int not null default 0,
  active      boolean not null default true,
  starts_at   timestamptz,
  ends_at     timestamptz,
  views       int not null default 0,
  clicks      int not null default 0,
  created_at  timestamptz not null default now()
);
alter table public.banners enable row level security;
drop policy if exists "banners readable" on public.banners;
create policy "banners readable" on public.banners for select
  using (active and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now())
         or coalesce((select is_admin from public.profiles where id = auth.uid()), false));
drop policy if exists "banners admin" on public.banners;
create policy "banners admin" on public.banners for all
  using (coalesce((select is_admin from public.profiles where id = auth.uid()), false))
  with check (coalesce((select is_admin from public.profiles where id = auth.uid()), false));
grant select on public.banners to anon, authenticated;
grant insert, update, delete on public.banners to authenticated;
grant usage on sequence public.banners_id_seq to authenticated;

create or replace function public.banner_event(p_id bigint, p_click boolean)
returns void language sql security definer set search_path = public as $$
  update public.banners set views = views + (case when p_click then 0 else 1 end),
                            clicks = clicks + (case when p_click then 1 else 0 end)
   where id = p_id;
$$;
grant execute on function public.banner_event(bigint, boolean) to anon, authenticated;

-- Admins upload banner images to banners/... in the photos bucket.
drop policy if exists "banner images upload" on storage.objects;
create policy "banner images upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'listing-images' and (storage.foldername(name))[1] = 'banners'
              and coalesce((select is_admin from public.profiles where id = auth.uid()), false));

-- Keep banner images during the nightly photo cleanup.
create or replace function public.orphan_photos()
returns table (name text) language sql stable security definer set search_path = public, storage as $$
  select o.name from storage.objects o
   where o.bucket_id = 'listing-images'
     and o.created_at < now() - interval '2 days'
     and (storage.foldername(o.name))[1] <> 'banners'
     and not exists (select 1 from public.listing_images i where i.url like '%/' || o.name)
     and not exists (select 1 from public.profiles p where p.avatar_url like '%/' || o.name)
     and not exists (select 1 from public.messages m where m.image_url like '%/' || o.name)
   limit 500;
$$;
revoke execute on function public.orphan_photos() from public, anon, authenticated;
grant execute on function public.orphan_photos() to service_role;

-- ---------- 4) AI helper: daily limit per user -----------------------
create table if not exists public.ai_usage (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day     date not null default current_date,
  uses    int not null default 0,
  primary key (user_id, day)
);
alter table public.ai_usage enable row level security;

-- Called by the ai-listing function (service role): returns false when over the limit.
create or replace function public.ai_take(p_user uuid, p_limit int)
returns boolean language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into public.ai_usage (user_id, uses) values (p_user, 1)
    on conflict (user_id, day) do update set uses = ai_usage.uses + 1
    returning uses into n;
  return n <= p_limit;
end; $$;
revoke execute on function public.ai_take(uuid, int) from public, anon, authenticated;
grant execute on function public.ai_take(uuid, int) to service_role;

-- ---------- 5) Price hint from similar listings ----------------------
-- Prices of similar active/sold listings in the same category (title words in common).
create or replace function public.price_hint(p_category_id int, p_title text)
returns jsonb language sql stable security definer set search_path = public as $$
  with words as (
    select w from unnest(string_to_array(public.ar_norm(coalesce(p_title, '')), ' ')) w where char_length(w) >= 3
  ),
  similar_items as (
    select l.price from public.listings l
     where l.category_id = p_category_id and l.status in ('active', 'reserved', 'sold') and l.price > 0
       and (not exists (select 1 from words)
            or exists (select 1 from words where public.ar_norm(l.title) like '%' || w || '%'))
     order by l.created_at desc limit 200
  )
  select case when count(*) < 3 then null else jsonb_build_object(
    'count', count(*),
    'low',   percentile_cont(0.25) within group (order by price),
    'mid',   percentile_cont(0.5)  within group (order by price),
    'high',  percentile_cont(0.75) within group (order by price)) end
  from similar_items;
$$;
grant execute on function public.price_hint(int, text) to authenticated;

select 'ok' as migration_014;
