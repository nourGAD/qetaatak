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

create or replace function public.admin_auto_deals()
returns jsonb language plpgsql stable security definer set search_path=public as $$
begin
  perform private.assert_admin();
  return jsonb_build_object('active', (select count(*) from external_products where provider like 'auto-deals:%' and verified_until > now() and expires_at > now()
    and exists(select 1 from auto_deal_sources s where 'auto-deals:'||s.id=provider and s.enabled and s.configured)),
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
