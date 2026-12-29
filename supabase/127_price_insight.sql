-- 127: "Is this price good?" + the sold price.
-- * listings.sold_price / sold_at: when a seller marks an ad sold the app asks (optional) for the final price.
-- * price_insight(listing): compares the ad's price with similar ads (same section, close title words, last
--   6 months; sold prices count first). Needs at least 4 similar ads, otherwise returns null.
-- Safe to run twice.
create extension if not exists pg_trgm;

alter table public.listings add column if not exists sold_price numeric check (sold_price is null or sold_price >= 0);
alter table public.listings add column if not exists sold_at timestamptz;

-- Owner sets the final price (or clears it with null).
create or replace function public.set_sold_price(p_listing bigint, p_price numeric)
returns void
language plpgsql security definer set search_path = public, private as $$
begin
  if p_price is not null and (p_price < 0 or p_price > 1e9 or private.price_is_phone(p_price)) then
    raise exception 'price_phone';
  end if;
  update public.listings
     set sold_price = p_price, sold_at = coalesce(sold_at, now())
   where id = p_listing and seller_id = auth.uid();
end $$;
revoke all on function public.set_sold_price(bigint, numeric) from public;
grant execute on function public.set_sold_price(bigint, numeric) to authenticated;

-- Remember when an ad became sold (for the insight window), whoever changed it.
create or replace function private.stamp_sold() returns trigger
language plpgsql as $$
begin
  if new.status = 'sold' and old.status is distinct from 'sold' then
    new.sold_at := coalesce(new.sold_at, now());
  end if;
  return new;
end $$;
drop trigger if exists listing_stamp_sold on public.listings;
create trigger listing_stamp_sold before update of status on public.listings
  for each row execute function private.stamp_sold();

create or replace function public.price_insight(p_listing bigint)
returns jsonb
language plpgsql stable security definer set search_path = public, extensions as $$
declare
  l record;
  n int; lo numeric; mid numeric; hi numeric; sold_n int;
  verdict text;
begin
  select id, category_id, price, title, condition into l from public.listings where id = p_listing;
  if l.id is null or coalesce(l.price, 0) <= 0 or l.category_id is null then return null; end if;

  with similar as (
    select coalesce(case when x.status = 'sold' then x.sold_price end, x.price) as p,
           (x.status = 'sold' and x.sold_price is not null) as sold
      from public.listings x
     where x.id <> l.id
       and x.category_id = l.category_id
       and x.status in ('active', 'reserved', 'sold')
       and coalesce(x.price, 0) > 0
       and coalesce(x.created_at, now()) > now() - interval '180 days'
       and word_similarity(public.ar_norm(l.title), x.search_text) >= 0.45
     order by word_similarity(public.ar_norm(l.title), x.search_text) desc
     limit 60
  )
  select count(*), count(*) filter (where sold),
         percentile_cont(0.25) within group (order by p),
         percentile_cont(0.5)  within group (order by p),
         percentile_cont(0.75) within group (order by p)
    into n, sold_n, lo, mid, hi
    from similar;

  if n < 4 then return null; end if;
  verdict := case
    when l.price < lo * 0.85 then 'low'
    when l.price > hi * 1.15 then 'high'
    else 'fair' end;
  return jsonb_build_object('n', n, 'sold', sold_n, 'low', round(lo), 'mid', round(mid), 'high', round(hi),
                            'price', l.price, 'verdict', verdict);
end $$;
revoke all on function public.price_insight(bigint) from public;
grant execute on function public.price_insight(bigint) to anon, authenticated;
