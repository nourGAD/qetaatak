-- Free, owner-approved merchant JSON feeds (server-side configuration only).
alter table public.external_products add column if not exists original_price numeric(12,2);
alter table public.external_products add column if not exists expires_at timestamptz;
alter table public.external_products add column if not exists verified_until timestamptz;
create table if not exists public.auto_deal_sources (
  id text primary key,
  name text not null,
  enabled boolean not null default true,
  configured boolean not null default true,
  last_run timestamptz,
  last_status text,
  accepted integer not null default 0,
  rejected integer not null default 0
);
alter table public.auto_deal_sources enable row level security;
revoke all on public.auto_deal_sources from public, anon, authenticated;
grant select, insert, update on public.auto_deal_sources to service_role;
create or replace function public.sync_auto_deal_sources(p_ids text[])
returns void language sql security definer set search_path = public as $$
  update public.auto_deal_sources set configured = false where not (id = any(p_ids));
$$;
revoke all on function public.sync_auto_deal_sources(text[]) from public, anon, authenticated;
grant execute on function public.sync_auto_deal_sources(text[]) to service_role;
-- Atomic snapshot replacement: preserve existing rows until a complete feed is received.
create or replace function public.replace_auto_deals(p_source text, p_offers jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists(select 1 from auto_deal_sources where id=p_source and enabled and configured) then return; end if;
  update external_products set verified_until=now() where provider = 'auto-deals:' || p_source;
  insert into external_products(provider,source,title,price,original_price,currency,image_url,product_url,query,expires_at,verified_until,updated_at)
  select 'auto-deals:' || p_source, r.source,r.title,r.price,r.original_price,r.currency,r.image_url,r.product_url,'deals:auto',r.expires_at,r.verified_until,r.updated_at
  from jsonb_to_recordset(p_offers) as r(source text,title text,price numeric,original_price numeric,currency text,image_url text,product_url text,expires_at timestamptz,verified_until timestamptz,updated_at timestamptz)
  where r.expires_at > now() and r.verified_until > now() and r.price > 0 and r.original_price > r.price
  on conflict (provider,product_url) do update set title=excluded.title, source=excluded.source,
    price=excluded.price,original_price=excluded.original_price,currency=excluded.currency,image_url=excluded.image_url,
    expires_at=excluded.expires_at,verified_until=excluded.verified_until,updated_at=excluded.updated_at;
end $$;
revoke all on function public.replace_auto_deals(text,jsonb) from public, anon, authenticated;
grant execute on function public.replace_auto_deals(text,jsonb) to service_role;

-- Count one successful outbound open per signed-in account, offer and UTC day.
-- This is an engagement estimate, not a purchase or affiliate commission.
create table if not exists public.auto_deal_clicks (
  product_id bigint not null references public.external_products(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  clicked_on date not null,
  primary key (product_id, user_id, clicked_on)
);
alter table public.auto_deal_clicks enable row level security;
revoke all on public.auto_deal_clicks from public, anon, authenticated;
create or replace function public.track_auto_deal_click(p_product bigint)
returns void language sql security definer set search_path=public as $$
  insert into auto_deal_clicks(product_id,user_id,clicked_on)
  select p.id,auth.uid(),(now() at time zone 'UTC')::date
  from external_products p join auto_deal_sources s on p.provider='auto-deals:'||s.id
  where p.id=p_product and auth.uid() is not null and s.enabled and s.configured
    and p.expires_at>now() and p.verified_until>now()
  on conflict do nothing;
$$;
revoke all on function public.track_auto_deal_click(bigint) from public,anon;
grant execute on function public.track_auto_deal_click(bigint) to authenticated;

create or replace function public.admin_auto_deals()
returns jsonb language plpgsql stable security definer set search_path=public as $$
begin
  perform private.assert_admin();
  return jsonb_build_object('active', (select count(*) from external_products where provider like 'auto-deals:%' and verified_until > now() and expires_at > now()
    and exists(select 1 from auto_deal_sources s where 'auto-deals:'||s.id=provider and s.enabled and s.configured)),
    'clicks_7d', (select count(*) from auto_deal_clicks where clicked_on >= (now() at time zone 'UTC')::date - 6),
    'sources', coalesce((select jsonb_agg(to_jsonb(s) order by s.name) from auto_deal_sources s), '[]'::jsonb));
end $$;
create or replace function public.admin_toggle_deal_source(p_id text,p_enabled boolean)
returns void language plpgsql security definer set search_path=public as $$
begin
  perform private.assert_admin();
  update auto_deal_sources set enabled=p_enabled where id=p_id;
end $$;
revoke all on function public.admin_auto_deals(), public.admin_toggle_deal_source(text,boolean) from public, anon;
grant execute on function public.admin_auto_deals(), public.admin_toggle_deal_source(text,boolean) to authenticated;

-- Reuse the existing private cron and vault credentials. No paid search calls on schedule.
create or replace function private.refresh_auto_deals()
returns void language plpgsql security definer set search_path = public, extensions as $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name='project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name='notify_secret';
  if v_url is null or v_secret is null then return; end if;
  perform net.http_post(url:=v_url||'/functions/v1/global-search',
    body:=jsonb_build_object('kind','deals_auto'),
    headers:=jsonb_build_object('Content-Type','application/json','x-notify-secret',v_secret),
    timeout_milliseconds:=150000);
end $$;
do $$ begin
  perform cron.unschedule('auto-deals') where exists(select 1 from cron.job where jobname='auto-deals');
  perform cron.schedule('auto-deals','0 */6 * * *','select private.refresh_auto_deals()');
end $$;

create or replace function public.auto_deal_visible(p_provider text,p_expiry timestamptz,p_verified timestamptz)
returns boolean language sql stable security definer set search_path=public as $$
  select p_provider not like 'auto-deals:%' or
   (p_expiry > now() and p_verified > now() and exists(select 1 from auto_deal_sources where 'auto-deals:'||id=p_provider and enabled and configured));
$$;
revoke all on function public.auto_deal_visible(text,timestamptz,timestamptz) from public;
grant execute on function public.auto_deal_visible(text,timestamptz,timestamptz) to anon,authenticated;
drop policy if exists auto_deals_active on public.external_products;
create policy auto_deals_active on public.external_products as restrictive for select to anon,authenticated
 using (public.auto_deal_visible(provider,expires_at,verified_until));

-- Atomic one-time referral registration; concurrent requests cannot overwrite the inviter.
create or replace function public.apply_invite_code(p_code text)
returns text language plpgsql security definer set search_path = public as $$
declare inviter public.profiles; created timestamptz; me text;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  select * into inviter from public.profiles where invite_code = upper(trim(coalesce(p_code, '')));
  if inviter.id is null then raise exception 'bad_code'; end if;
  if inviter.id = auth.uid() then raise exception 'own_code'; end if;
  select u.created_at into created from auth.users u where u.id = auth.uid();
  if created < now() - interval '30 days' then raise exception 'too_late'; end if;
  insert into public.profile_private (user_id) values (auth.uid()) on conflict (user_id) do nothing;
  update public.profile_private set referred_by = inviter.id, referred_at = now()
   where user_id = auth.uid() and referred_by is null;
  if not found then raise exception 'already'; end if;
  select name into me from public.profiles where id = auth.uid();
  perform private.call_notify(jsonb_build_object('type', 'invite_joined', 'user_id', inviter.id, 'name', coalesce(me, '')));
  return inviter.name;
end; $$;


-- Only published listings earn points; retain all past reward claims.
create or replace function private.points_of(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  with c as (
    select
      (select count(*) from public.listings l where l.seller_id = p_user and l.status in ('active', 'reserved', 'sold'))::int as listings,
      (select count(*) from public.profile_private r where r.referred_by = p_user)::int as invites,
      (select coalesce(phone_verified, false) from public.profiles where id = p_user) as phone_ok,
      (select count(*) from public.seller_reviews v where v.seller_id = p_user)::int as reviews,
      (select count(*) from public.social_follows f where f.user_id = p_user)::int as follows
  )
  select jsonb_build_object(
    'listings', listings, 'invites', invites, 'phone_verified', phone_ok, 'reviews', reviews, 'follows', follows,
    'followed', coalesce((select jsonb_agg(platform) from public.social_follows where user_id = p_user), '[]'::jsonb),
    'points', listings * 10 + invites * 50 + (case when phone_ok then 20 else 0 end) + reviews * 5 + follows * 10,
    'claimed', coalesce((select jsonb_agg(reward) from public.reward_claims where user_id = p_user), '[]'::jsonb))
  from c;
$$;

-- Upserts of existing reviews remain supported, but review ownership cannot be reassigned.
create or replace function private.lock_review_identity()
returns trigger language plpgsql set search_path=public as $$
begin
  if new.seller_id is distinct from old.seller_id or new.reviewer_id is distinct from old.reviewer_id
     or new.id is distinct from old.id or new.created_at is distinct from old.created_at then
    raise exception 'review_identity';
  end if;
  return new;
end $$;
drop trigger if exists lock_review_identity on public.seller_reviews;
create trigger lock_review_identity before update on public.seller_reviews
  for each row execute function private.lock_review_identity();
