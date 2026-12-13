-- 052: coupons from affiliate networks (Admitad), refreshed automatically next to the manual ones.
-- Each network coupon keeps its own id; coupons that disappear from the network are switched off.
alter table public.coupons add column if not exists source text;        -- null = added by an admin
alter table public.coupons add column if not exists external_id text;
alter table public.coupons add column if not exists region text;        -- 'EG' or 'EG,SA,AE' (null = everywhere)
alter table public.coupons add column if not exists image_url text;
create unique index if not exists coupons_source_external_idx on public.coupons (source, external_id) where source is not null;

create or replace function public.replace_source_coupons(p_source text, p_rows jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into public.coupons (source, external_id, store, title, code, url, expires_at, region, image_url, active, sort)
  select p_source, r.external_id, left(r.store, 80), left(r.title, 200), nullif(left(r.code, 60), ''), r.url,
         r.expires_at, nullif(r.region, ''), r.image_url, true, 100
    from jsonb_to_recordset(p_rows) as r(external_id text, store text, title text, code text, url text,
                                         expires_at timestamptz, region text, image_url text)
   where r.external_id is not null and coalesce(r.title, '') <> '' and coalesce(r.store, '') <> ''
     and (r.expires_at is null or r.expires_at > now())
     and r.url like 'https://%'
  on conflict (source, external_id) where source is not null do update
     set store = excluded.store, title = excluded.title, code = excluded.code, url = excluded.url,
         expires_at = excluded.expires_at, region = excluded.region, image_url = excluded.image_url, active = true;
  get diagnostics n = row_count;
  -- Gone from the network: hide it.
  update public.coupons set active = false
   where source = p_source and active
     and external_id not in (select r.external_id from jsonb_to_recordset(p_rows) as r(external_id text));
  return n;
end; $$;
revoke all on function public.replace_source_coupons(text, jsonb) from public, anon, authenticated;
grant execute on function public.replace_source_coupons(text, jsonb) to service_role;
