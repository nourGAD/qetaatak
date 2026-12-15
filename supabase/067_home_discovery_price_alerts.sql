-- Real observed price drops; no manufactured comparison prices and no paid search calls.
alter table public.external_products add column if not exists previous_price numeric(12,2);
alter table public.external_products add column if not exists price_dropped_at timestamptz;
create index if not exists external_products_recent_drop_idx on public.external_products(currency, price_dropped_at desc)
  where price_dropped_at is not null;

create table if not exists public.external_price_watches (
  user_id uuid not null references public.profiles(id) on delete cascade,
  product_id bigint not null references public.external_products(id) on delete cascade,
  baseline_price numeric(12,2) not null check (baseline_price > 0),
  currency text not null,
  created_at timestamptz not null default now(),
  primary key(user_id, product_id)
);
alter table public.external_price_watches enable row level security;
revoke all on public.external_price_watches from public, anon, authenticated;
grant select on public.external_price_watches to authenticated;
grant select on public.external_price_watches to service_role;
drop policy if exists "own price watches" on public.external_price_watches;
create policy "own price watches" on public.external_price_watches for select to authenticated using (user_id = auth.uid());
create index if not exists external_price_watches_product_idx on public.external_price_watches(product_id);

create or replace function public.set_external_price_watch(p_product bigint,p_enabled boolean)
returns void language plpgsql security definer set search_path = pg_catalog, private as $$
declare me uuid := auth.uid(); p public.external_products;
begin
  if me is null then raise exception 'login'; end if;
  if not p_enabled then
    delete from public.external_price_watches where user_id=me and product_id=p_product;
    return;
  end if;
  perform pg_advisory_xact_lock(hashtextextended(me::text, 0));
  if exists (select 1 from public.external_price_watches where user_id=me and product_id=p_product) then return; end if;
  if (select count(*) from public.external_price_watches where user_id=me) >= 100 then
    raise exception 'watch limit';
  end if;
  select * into p from public.external_products where id=p_product;
  if not found or p.price is null or p.price <= 0 then raise exception 'price unavailable'; end if;
  insert into public.external_price_watches(user_id,product_id,baseline_price,currency)
  values(me,p.id,p.price,p.currency) on conflict do nothing;
end $$;
revoke all on function public.set_external_price_watch(bigint,boolean) from public,anon,authenticated;
grant execute on function public.set_external_price_watch(bigint,boolean) to authenticated;

create or replace function private.capture_external_price_change()
returns trigger language plpgsql set search_path = pg_catalog as $$
begin
  if new.currency is distinct from old.currency or new.price is null or new.price <= 0 or new.price > old.price then
    new.previous_price := null; new.price_dropped_at := null;
  elsif new.price < old.price and old.price > 0 then
    new.previous_price := old.price; new.price_dropped_at := now();
  else
    new.previous_price := old.previous_price; new.price_dropped_at := old.price_dropped_at;
  end if;
  return new;
end $$;
drop trigger if exists external_capture_price_change on public.external_products;
create trigger external_capture_price_change before update of price,currency on public.external_products
for each row execute function private.capture_external_price_change();

create or replace function private.notify_external_price_change()
returns trigger language plpgsql security definer set search_path = pg_catalog,private as $$
declare w record; nid bigint; t text; b text;
begin
  if new.price is null or old.price is null or new.price <= 0 or new.price >= old.price
     or new.currency is distinct from old.currency then return null; end if;
  if new.provider like 'auto-deals:%' and (new.expires_at is null or new.expires_at <= now()
      or new.verified_until is null or new.verified_until <= now()) then return null; end if;
  for w in
    with changed as (
      update public.external_price_watches set baseline_price = new.price
        where product_id = new.id and currency = new.currency and baseline_price > new.price
        returning user_id
    )
    select c.user_id, coalesce(p.locale,'ar') as locale from changed c
    join public.profiles p on p.id=c.user_id where not p.is_banned
  loop
    t := case when w.locale='en' then 'A watched product''s price dropped' else 'سعر منتج بتراقبه نزل' end;
    b := left(new.title,180) || ': ' || old.price || ' → ' || new.price || ' ' || new.currency;
    insert into public.notifications(user_id,title,body,data,group_key)
      values(w.user_id,t,b,'{"type":"open","screen":"priceWatch"}'::jsonb,'external-price:' || new.id)
      returning id into nid;
    begin
      perform private.call_notify(jsonb_build_object('type','external_price_drop_push','notification_id',nid));
    exception when others then
      -- Inbox alert persists even if network dispatch is unavailable.
      null;
    end;
  end loop;
  return null;
end $$;
revoke all on function private.notify_external_price_change() from public,anon,authenticated;
drop trigger if exists external_notify_price_change on public.external_products;
create trigger external_notify_price_change after update of price,currency on public.external_products
for each row execute function private.notify_external_price_change();

create or replace function public.home_price_drops(p_currency text)
returns setof public.external_products language sql stable security invoker set search_path = pg_catalog as $$
  select * from public.external_products
  where currency = p_currency and price > 0 and previous_price > price
    and price_dropped_at > now() - interval '7 days' and updated_at > now() - interval '7 days'
    and (provider not like 'auto-deals:%' or (expires_at > now() and verified_until > now()))
  order by price_dropped_at desc limit 12;
$$;
revoke all on function public.home_price_drops(text) from public;
grant execute on function public.home_price_drops(text) to anon,authenticated;

-- Expose only a fixed safe shopping vocabulary, never arbitrary user-entered search text.
create or replace function public.home_trending_searches(p_lang text)
returns text[] language sql stable security definer set search_path = pg_catalog,private as $$
  with vocabulary(ar,en,aliases) as (values
    ('آيفون','iPhone',array['آيفون','ايفون','iphone']),
    ('سامسونج','Samsung',array['سامسونج','samsung']),
    ('موبايل','Mobile phone',array['موبايل','موبايلات','mobile phone','phone']),
    ('لاب توب','Laptop',array['لاب توب','لابتوب','laptop']),
    ('تليفزيون','TV',array['تليفزيون','تلفزيون','شاشة','tv']),
    ('ثلاجة','Refrigerator',array['ثلاجة','تلاجة','refrigerator','fridge']),
    ('غسالة','Washing machine',array['غسالة','washing machine']),
    ('تكييف','Air conditioner',array['تكييف','air conditioner']),
    ('سماعات','Headphones',array['سماعات','headphones']),
    ('قطع غيار','Car parts',array['قطع غيار','car parts']),
    ('أثاث','Furniture',array['أثاث','اثاث','furniture']),
    ('ملابس','Clothing',array['ملابس','clothing','clothes'])
  ), counts as (
    select v.ar,v.en,sum(s.n) as n from vocabulary v
    join public.search_terms s on s.query=any(v.aliases) and s.day=private.cairo_today()
    group by v.ar,v.en having sum(s.n)>=3 order by n desc,v.en limit 6
  )
  select coalesce(array_agg(case when p_lang='en' then en else ar end order by n desc,en),'{}'::text[]) from counts;
$$;
revoke all on function public.home_trending_searches(text) from public;
grant execute on function public.home_trending_searches(text) to anon,authenticated;

-- Migration smoke test runs only against a transaction-local temporary table.
do $$
begin
  create temporary table qetaatak_drop_smoke (price numeric, currency text, previous_price numeric, price_dropped_at timestamptz) on commit drop;
  create trigger qetaatak_drop_smoke_trigger before update of price,currency on qetaatak_drop_smoke
  for each row execute function private.capture_external_price_change();
  insert into qetaatak_drop_smoke values(100,'EGP',null,null);
  update qetaatak_drop_smoke set price=80;
  if not exists(select 1 from qetaatak_drop_smoke where previous_price=100 and price_dropped_at is not null) then
    raise exception 'price drop smoke test failed';
  end if;
  update qetaatak_drop_smoke set price=80;
  if not exists(select 1 from qetaatak_drop_smoke where previous_price=100 and price_dropped_at is not null) then
    raise exception 'same-price smoke test failed';
  end if;
  update qetaatak_drop_smoke set price=90;
  if exists(select 1 from qetaatak_drop_smoke where previous_price is not null or price_dropped_at is not null) then
    raise exception 'price rise smoke test failed';
  end if;
  update qetaatak_drop_smoke set price=40,currency='USD';
  if exists(select 1 from qetaatak_drop_smoke where previous_price is not null or price_dropped_at is not null) then
    raise exception 'currency smoke test failed';
  end if;
  drop table qetaatak_drop_smoke;
end $$;
