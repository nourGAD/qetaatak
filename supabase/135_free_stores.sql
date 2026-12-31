-- 135: stores are free during the launch.
-- * open_free_store(name): anyone opens a store at once — 30 days free, no request, no payment.
-- * The store becomes free for life once it has 30 live products or 15 followers (checked daily + told once).
-- * Every store gets 2 free "feature for 3 days" a month for its products (store_feature).
-- Safe to run twice.

create table if not exists private.store_events (
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind    text not null,             -- 'opened' | 'lifetime'
  at      timestamptz not null default now(),
  primary key (user_id, kind)
);

create table if not exists public.store_boosts (
  id         bigserial primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  listing_id bigint not null references public.listings(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.store_boosts enable row level security;
drop policy if exists "store boosts own read" on public.store_boosts;
create policy "store boosts own read" on public.store_boosts for select to authenticated using (user_id = auth.uid());

-- Open a free store now (once per account; extending later comes from the life-time rule or the admin).
create or replace function public.open_free_store(p_name text default null)
returns jsonb language plpgsql security definer set search_path = public, private as $$
declare me uuid := auth.uid(); v_until timestamptz; v_name text := nullif(trim(coalesce(p_name, '')), '');
begin
  if me is null then raise exception 'login'; end if;
  if coalesce((select is_banned from public.profiles where id = me), false) then raise exception 'banned'; end if;
  if exists (select 1 from public.profiles where id = me and is_store and (store_until is null or store_until > now())) then
    return jsonb_build_object('already', true, 'until', (select store_until from public.profiles where id = me));
  end if;
  if exists (select 1 from private.store_events where user_id = me and kind = 'opened') then
    raise exception 'store_trial_used';
  end if;
  v_until := private.grant_store(me, 30);
  update public.profiles set store_name = coalesce(v_name, store_name, name) where id = me;
  insert into private.store_events (user_id, kind) values (me, 'opened') on conflict do nothing;
  perform private.auto_message(me, 'store_opened',
    'مبروك! متجرك على قطعتك اتفتح ببلاش 🎉 ' ||
    'ضيف 30 منتج أو اوصل لـ 15 متابع ويبقى المتجر ببلاش على طول. ' ||
    'وعندك كل شهر مرتين تميّز فيهم منتج 3 أيام ببلاش. ارفع منتجاتك كلها مرة واحدة من Excel من «إعلاناتي».');
  return jsonb_build_object('until', v_until);
end $$;
revoke all on function public.open_free_store(text) from public, anon;
grant execute on function public.open_free_store(text) to authenticated;

-- Feature one of my products for 3 days (stores: 2 a month).
create or replace function public.store_feature(p_listing bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); used int; lim int := 2;
begin
  if me is null then raise exception 'login'; end if;
  if not exists (select 1 from public.profiles where id = me and is_store and (store_until is null or store_until > now())) then
    raise exception 'not_store';
  end if;
  if not exists (select 1 from public.listings where id = p_listing and seller_id = me and status = 'active') then
    raise exception 'not_allowed';
  end if;
  select count(*) into used from public.store_boosts where user_id = me and created_at >= date_trunc('month', now());
  if used >= lim then raise exception 'boost_limit'; end if;
  update public.listings set featured_until = greatest(coalesce(featured_until, now()), now()) + interval '3 days' where id = p_listing;
  insert into public.store_boosts (user_id, listing_id) values (me, p_listing);
  return jsonb_build_object('left', lim - used - 1);
end $$;
revoke all on function public.store_feature(bigint) from public, anon;
grant execute on function public.store_feature(bigint) to authenticated;

create or replace function public.store_boosts_left()
returns int language sql stable security definer set search_path = public as $$
  select greatest(0, 2 - (select count(*)::int from public.store_boosts
                           where user_id = auth.uid() and created_at >= date_trunc('month', now())));
$$;
grant execute on function public.store_boosts_left() to authenticated;

-- Daily: stores with 30 live products or 15 followers become free for life.
create or replace function private.store_lifetime_check()
returns int language plpgsql security definer set search_path = public, private as $$
declare r record; n int := 0;
begin
  for r in
    select p.id from public.profiles p
     where p.is_store and p.store_until is not null
       and not exists (select 1 from private.store_events e where e.user_id = p.id and e.kind = 'lifetime')
       and ((select count(*) from public.listings l where l.seller_id = p.id and l.status = 'active') >= 30
            or (select count(*) from public.follows f where f.seller_id = p.id) >= 15)
  loop
    perform private.grant_store(r.id, null);
    insert into private.store_events (user_id, kind) values (r.id, 'lifetime') on conflict do nothing;
    perform private.auto_message(r.id, 'store_lifetime', 'متجرك بقى ببلاش على طول 🎉 شكرًا إنك معانا على قطعتك!');
    n := n + 1;
  end loop;
  return n;
end $$;

do $$ begin
  perform cron.unschedule('store-lifetime') where exists (select 1 from cron.job where jobname = 'store-lifetime');
  perform cron.schedule('store-lifetime', '17 6 * * *', $c$ select private.store_lifetime_check() $c$);
end $$;

select json_build_object('lifetime_now', private.store_lifetime_check(),
                         'stores', (select count(*) from public.profiles where is_store));
