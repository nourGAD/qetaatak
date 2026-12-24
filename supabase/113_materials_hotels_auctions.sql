-- Building materials prices, a hotels & resorts section, and auctions (bidding on an ad). Safe to rerun.

-- 1) Building materials prices (filled by the "materials_pull" search; the admin can correct any price).
create table if not exists public.material_prices (
  key          text primary key,
  country      text not null default 'EG',
  name_ar      text not null,
  name_en      text not null,
  unit         text not null default 'ton',
  price        numeric,
  prev_price   numeric,
  source       text,
  price_date   date,
  manual_until timestamptz,
  updated_at   timestamptz not null default now()
);
alter table public.material_prices enable row level security;
drop policy if exists "materials readable" on public.material_prices;
create policy "materials readable" on public.material_prices for select using (true);
revoke all on public.material_prices from anon, authenticated;
grant select on public.material_prices to anon, authenticated;
grant all on public.material_prices to service_role;

create or replace function public.admin_set_material_price(p_key text, p_price numeric)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  update public.material_prices
     set prev_price = case when price is distinct from p_price then price else prev_price end,
         price = p_price, source = 'قطعتك', price_date = (now() at time zone 'Africa/Cairo')::date,
         manual_until = now() + interval '2 days', updated_at = now()
   where key = p_key;
end; $$;
revoke all on function public.admin_set_material_price(text, numeric) from public, anon;
grant execute on function public.admin_set_material_price(text, numeric) to authenticated;

insert into public.material_prices (key, name_ar, name_en, unit) values
  ('steel_ezz', 'حديد عز', 'Ezz steel', 'ton'),
  ('steel_beshay', 'حديد بشاي', 'Beshay steel', 'ton'),
  ('steel_egyptian', 'حديد المصريين', 'Al Masryeen steel', 'ton'),
  ('steel_garhy', 'حديد الجارحي', 'Al Garhy steel', 'ton'),
  ('steel_suez', 'حديد السويس للصلب', 'Suez Steel', 'ton'),
  ('steel_marakby', 'حديد المراكبي', 'Al Marakby steel', 'ton'),
  ('cement_suez', 'أسمنت السويس', 'Suez cement', 'ton'),
  ('cement_helwan', 'أسمنت حلوان', 'Helwan cement', 'ton'),
  ('cement_arish', 'أسمنت العريش (العسكري)', 'Arish cement (army)', 'ton'),
  ('cement_masryeen', 'أسمنت المصريين', 'Al Masryeen cement', 'ton'),
  ('cement_sinai', 'أسمنت سيناء', 'Sinai cement', 'ton'),
  ('bricks_red', 'طوب أحمر', 'Red bricks', 'thousand')
on conflict (key) do nothing;

-- 2) Hotels & resorts: hotels and resorts post their offers; the section also shows prices from booking sites.
select private.add_category('فنادق ومنتجعات',          'Hotels & Resorts',        null,               'hotel', 7);
select private.add_category('عروض الفنادق',             'Hotel Offers',            'Hotels & Resorts', 'medoffer', 1);
select private.add_category('الساحل الشمالي والعلمين',  'North Coast',             'Hotels & Resorts', 'hotel', 2);
select private.add_category('الغردقة والبحر الأحمر',    'Hurghada & Red Sea',      'Hotels & Resorts', 'hotel', 3);
select private.add_category('شرم الشيخ ودهب',          'Sharm El Sheikh & Dahab', 'Hotels & Resorts', 'hotel', 4);
select private.add_category('العين السخنة',             'Ain Sokhna',              'Hotels & Resorts', 'hotel', 5);
select private.add_category('فنادق القاهرة والجيزة',    'Cairo & Giza Hotels',     'Hotels & Resorts', 'hotel', 6);
select private.add_category('الأقصر وأسوان',            'Luxor & Aswan',           'Hotels & Resorts', 'hotel', 7);
select private.add_category('شاليهات وفيلات',          'Chalets & Villas',        'Hotels & Resorts', 'hotel', 8);

-- 3) Auctions: an ad can be sold by bidding (attrs.auction = true, attrs.auction_end, attrs.step).
create table if not exists public.bids (
  id         bigserial primary key,
  listing_id bigint not null references public.listings(id) on delete cascade,
  user_id    uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  amount     numeric not null check (amount > 0),
  created_at timestamptz not null default now()
);
create index if not exists bids_listing_idx on public.bids (listing_id, amount desc);
alter table public.bids enable row level security;
revoke all on public.bids from anon, authenticated;
grant all on public.bids to service_role;

alter table public.listings add column if not exists auction_closed boolean not null default false;

-- Current state of an auction (anyone can read; bidders are shown by first name only).
create or replace function public.auction_state(p_listing bigint)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'top', (select amount from public.bids where listing_id = p_listing order by amount desc, created_at limit 1),
    'count', (select count(*) from public.bids where listing_id = p_listing),
    'mine', (select max(amount) from public.bids where listing_id = p_listing and user_id = auth.uid()),
    'leader_me', coalesce((select user_id = auth.uid() from public.bids where listing_id = p_listing order by amount desc, created_at limit 1), false),
    'recent', coalesce((select jsonb_agg(jsonb_build_object('amount', b.amount, 'at', b.created_at,
                 'name', split_part(coalesce(p.name, 'مزايد'), ' ', 1)) order by b.amount desc)
               from (select * from public.bids where listing_id = p_listing order by amount desc limit 5) b
               left join public.profiles p on p.id = b.user_id), '[]'::jsonb),
    'closed', (select auction_closed from public.listings where id = p_listing));
$$;
grant execute on function public.auction_state(bigint) to anon, authenticated;

create or replace function public.place_bid(p_listing bigint, p_amount numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare l public.listings; top numeric; step numeric; ends timestamptz; prev_leader uuid;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  select * into l from public.listings where id = p_listing for update;
  if l.id is null or coalesce((l.attrs->>'auction')::boolean, false) is not true then raise exception 'not_auction'; end if;
  if l.status <> 'active' or l.auction_closed then raise exception 'auction_ended'; end if;
  ends := (l.attrs->>'auction_end')::timestamptz;
  if ends is null or ends <= now() then raise exception 'auction_ended'; end if;
  if l.seller_id = auth.uid() then raise exception 'own_auction'; end if;
  if exists (select 1 from public.user_blocks b where (b.blocker_id = l.seller_id and b.blocked_id = auth.uid())) then raise exception 'call_blocked'; end if;
  if not public.take_rate('bid:' || auth.uid(), 30, 3600) then raise exception 'rate_limited'; end if;
  step := greatest(coalesce((l.attrs->>'step')::numeric, 0), 1);
  select amount, user_id into top, prev_leader from public.bids where listing_id = p_listing order by amount desc, created_at limit 1;
  if p_amount < coalesce(top + step, l.price) then
    raise exception 'bid_low:%', coalesce(top + step, l.price);
  end if;
  insert into public.bids (listing_id, user_id, amount) values (p_listing, auth.uid(), p_amount);
  -- A bid in the last 5 minutes adds 5 minutes, so nobody wins by sniping.
  if ends < now() + interval '5 minutes' then
    update public.listings set attrs = attrs || jsonb_build_object('auction_end', now() + interval '5 minutes') where id = p_listing;
  end if;
  perform private.call_notify(jsonb_build_object('type', 'bid', 'listing_id', p_listing, 'amount', p_amount,
    'seller', l.seller_id, 'outbid', case when prev_leader is distinct from auth.uid() then prev_leader end));
  return public.auction_state(p_listing);
end; $$;
revoke all on function public.place_bid(bigint, numeric) from public, anon;
grant execute on function public.place_bid(bigint, numeric) to authenticated;

-- Close ended auctions: the winner and the seller get a chat with each other and a notice.
create or replace function private.close_auctions()
returns int language plpgsql security definer set search_path = public as $$
declare l record; w record; conv bigint; n int := 0;
begin
  for l in select * from public.listings
            where coalesce((attrs->>'auction')::boolean, false) and not auction_closed
              and (attrs->>'auction_end')::timestamptz <= now()
  loop
    update public.listings set auction_closed = true where id = l.id;
    select user_id, amount into w from public.bids where listing_id = l.id order by amount desc, created_at limit 1;
    if w.user_id is null then
      perform private.auto_message(l.seller_id, 'auction_none', '🔨 المزاد على «' || l.title || '» خلص من غير مزايدات. تقدر تعدّل السعر وتفتح مزاد جديد أو تبيعه عادي.');
    else
      insert into public.conversations (listing_id, buyer_id, seller_id) values (l.id, w.user_id, l.seller_id)
        on conflict do nothing returning id into conv;
      if conv is null then
        select id into conv from public.conversations where listing_id = l.id and buyer_id = w.user_id and seller_id = l.seller_id;
      end if;
      if conv is not null then
        insert into public.messages (conversation_id, sender_id, body)
        values (conv, w.user_id, '🔨 كسبت المزاد على «' || l.title || '» بـ ' || w.amount::bigint || ' — نتفق على الاستلام؟');
      end if;
      update public.listings set status = 'reserved' where id = l.id and status = 'active';
      perform private.auto_message(l.seller_id, 'auction_won', '🔨 المزاد على «' || l.title || '» خلص! أعلى سعر ' || w.amount::bigint || '. افتح الرسايل واتفق مع الكسبان.');
    end if;
    n := n + 1;
  end loop;
  return n;
end; $$;

do $$
begin
  perform cron.unschedule('close-auctions') where exists (select 1 from cron.job where jobname = 'close-auctions');
  perform cron.schedule('close-auctions', '*/5 * * * *', $c$select private.close_auctions()$c$);
end $$;

select json_build_object('materials', (select count(*) from public.material_prices),
  'hotels', (select count(*) from public.categories where name_en in ('Hotels & Resorts', 'Hotel Offers', 'North Coast')),
  'bids_table', to_regclass('public.bids') is not null);
