-- 069: daily price history for store products, and the 30-day low/high on each product
-- (for the "lowest price in 30 days" badge and the price chart). Safe to rerun.
create table if not exists public.external_price_history (
  product_id bigint not null references public.external_products(id) on delete cascade,
  day        date not null default current_date,
  price      numeric(12,2) not null check (price > 0),
  currency   text not null,
  primary key (product_id, day)
);
alter table public.external_price_history enable row level security;
drop policy if exists "price history readable" on public.external_price_history;
create policy "price history readable" on public.external_price_history for select using (true);
grant select on public.external_price_history to anon, authenticated;

alter table public.external_products add column if not exists low_30 numeric(12,2);
alter table public.external_products add column if not exists high_30 numeric(12,2);
alter table public.external_products add column if not exists tracked_since date;

-- Before the row is saved: the 30-day low/high including the new price.
create or replace function private.external_price_window()
returns trigger language plpgsql security definer set search_path = pg_catalog as $$
declare lo numeric; hi numeric; first_day date;
begin
  if new.price is null or new.price <= 0 then return new; end if;
  select min(h.price), max(h.price), min(h.day) into lo, hi, first_day
    from public.external_price_history h
   where h.product_id = new.id and h.currency = new.currency and h.day > current_date - 30;
  new.low_30 := least(coalesce(lo, new.price), new.price);
  new.high_30 := greatest(coalesce(hi, new.price), new.price);
  new.tracked_since := coalesce((select min(day) from public.external_price_history where product_id = new.id), current_date);
  return new;
end $$;
drop trigger if exists external_price_window on public.external_products;
create trigger external_price_window before insert or update of price, currency on public.external_products
for each row execute function private.external_price_window();

-- After it is saved: one point per product per day (the lowest price seen that day).
create or replace function private.external_price_record()
returns trigger language plpgsql security definer set search_path = pg_catalog as $$
begin
  if new.price is null or new.price <= 0 then return null; end if;
  insert into public.external_price_history as h (product_id, day, price, currency)
  values (new.id, current_date, new.price, new.currency)
  on conflict (product_id, day) do update
    set price = case when h.currency = excluded.currency then least(h.price, excluded.price) else excluded.price end,
        currency = excluded.currency;
  return null;
end $$;
drop trigger if exists external_price_record on public.external_products;
create trigger external_price_record after insert or update of price, currency on public.external_products
for each row execute function private.external_price_record();

-- Start the history from what we already know: the earlier (higher) price on the day it dropped, and today's price.
insert into public.external_price_history (product_id, day, price, currency)
select id, (price_dropped_at at time zone 'Africa/Cairo')::date - 1, previous_price, currency
  from public.external_products
 where previous_price > 0 and price_dropped_at is not null
on conflict do nothing;
insert into public.external_price_history (product_id, day, price, currency)
select id, current_date, price, currency from public.external_products where price > 0
on conflict do nothing;
update public.external_products p set
  low_30 = w.lo, high_30 = w.hi, tracked_since = w.first_day
from (select product_id, min(price) lo, max(price) hi, min(day) first_day
        from public.external_price_history where day > current_date - 30 group by product_id) w
where w.product_id = p.id;

-- Keep the history small: a year per product.
do $$ begin
  perform cron.unschedule('price-history-trim');
exception when others then null; end $$;
select cron.schedule('price-history-trim', '17 3 * * *',
  $$delete from public.external_price_history where day < current_date - 365$$);

select (select count(*) from public.external_price_history) as history_points,
       (select count(*) from public.external_products where high_30 > price and price <= low_30) as at_30_day_low;
