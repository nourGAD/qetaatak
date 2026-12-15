-- Source review dates are not checkout guarantees.
alter table public.coupons add column if not exists verified_at timestamptz;
update public.coupons set verified_at = '2026-12-14 00:00:00+02'::timestamptz
where verified_at is null and region = 'EG' and (
  (lower(store) = 'adidas' and url = 'https://adidas.com.eg/' and title like '%999%')
  or (lower(store) = 'noon' and code = 'OM30' and url = 'https://www.noon.com/egypt-ar/')
);

create table if not exists private.admin_change_log (
  id bigint generated always as identity primary key,
  happened_at timestamptz not null default now(),
  actor uuid not null,
  object_name text not null,
  operation text not null
);
alter table private.admin_change_log enable row level security;
revoke all on private.admin_change_log from public, anon, authenticated;

create or replace function private.record_admin_change()
returns trigger language plpgsql security definer set search_path = pg_catalog, private as $$
begin
  if tg_op = 'UPDATE' and tg_table_name = 'coupons' then
    if (to_jsonb(new) - 'copies') = (to_jsonb(old) - 'copies') then
      return null;
    end if;
  end if;
  if auth.uid() is not null and private.is_admin() then
    insert into private.admin_change_log(actor, object_name, operation)
      values (auth.uid(), tg_table_name, tg_op);
  end if;
  return null;
end; $$;
revoke all on function private.record_admin_change() from public, anon, authenticated;
drop trigger if exists qetaatak_audit_coupons on public.coupons;
create trigger qetaatak_audit_coupons after insert or update or delete on public.coupons
for each row execute function private.record_admin_change();
drop trigger if exists qetaatak_audit_config on public.app_config;
create trigger qetaatak_audit_config after insert or update or delete on public.app_config
for each row execute function private.record_admin_change();

create or replace function public.admin_recent_changes()
returns jsonb language plpgsql security definer set search_path = pg_catalog, private as $$
begin
  perform private.assert_admin();
  return coalesce((select jsonb_agg(to_jsonb(a) order by a.id desc)
    from (select id, happened_at, object_name, operation from private.admin_change_log
      order by id desc limit 100) a), '[]'::jsonb);
end; $$;
revoke all on function public.admin_recent_changes() from public, anon;
grant execute on function public.admin_recent_changes() to authenticated;

-- Changing the material coupon details invalidates a previously recorded review.
create or replace function private.reset_coupon_review()
returns trigger language plpgsql set search_path = pg_catalog as $$
begin
  if (new.title, new.code, new.url, new.expires_at, new.region) is distinct from
     (old.title, old.code, old.url, old.expires_at, old.region) then
    if not (coalesce(auth.role(), '') = 'service_role' and new.source in ('admitad','awin')
      and new.verified_at is distinct from old.verified_at) then
      new.verified_at := null;
    end if;
  end if;
  return new;
end; $$;
drop trigger if exists qetaatak_coupon_review_reset on public.coupons;
create trigger qetaatak_coupon_review_reset before update on public.coupons
for each row execute function private.reset_coupon_review();

-- Official published offers reviewed 2026-12-15. Actual redemption remains subject to merchant eligibility.
-- https://www.cibeg.com/en/personal/segments/plus
-- https://banquemisr.com/ar-EG/Pages/credit-card-offers/Flyin
with offers(store, title, code, url, region) as (
  values
    ('La Blanca', E'خصم 10% أونلاين لعملاء CIB Plus؛ لا يجمع مع خصومات أخرى.\n10% online for eligible CIB Plus customers; not combinable.', 'CIBPLUS10', 'https://www.cibeg.com/en/personal/segments/plus', 'EG'),
    ('Mystic', E'خصم 10% أونلاين لعملاء CIB Plus؛ لا يجمع مع خصومات أخرى.\n10% online for eligible CIB Plus customers; not combinable.', 'CIBPLUS10', 'https://www.cibeg.com/en/personal/segments/plus', 'EG'),
    ('Cache', E'خصم 10% أونلاين لعملاء CIB Plus؛ لا يجمع مع خصومات أخرى.\n10% online for eligible CIB Plus customers; not combinable.', 'CIBPLUS10', 'https://www.cibeg.com/en/personal/segments/plus', 'EG'),
    ('Sunrise Hotels', E'خصم 15% على الحجز بكارت CIB Plus؛ اختار Rate Access/Corporate Code.\n15% off bookings with a CIB Plus card; choose Rate Access/Corporate Code.', 'SRCIBPLUS', 'https://www.cibeg.com/en/personal/segments/plus', 'EG'),
    ('Flyin', E'للمقيمين بالخارج بكارت بنك مصر: حتى 5% طيران (حد 4000 ج.م)، 10% فنادق (6000)، 15% باقات (10000).\nFor expats with Banque Misr cards: up to 5% flights, 10% hotels, 15% packages; caps apply.', 'BMGLOBAL', 'https://banquemisr.com/ar-EG/Pages/credit-card-offers/Flyin', null)
)
insert into public.coupons(store,title,code,url,region,expires_at,active,sort,verified_at)
select o.store,o.title,o.code,o.url,o.region,'2026-12-31 23:59:59+02'::timestamptz,true,0,'2026-12-15 00:00:00+02'::timestamptz
from offers o
where now() < '2026-12-31 23:59:59+02'::timestamptz
  and not exists (select 1 from public.coupons c where lower(trim(c.store))=lower(o.store)
    and upper(trim(c.code))=upper(o.code));

-- Only the service-role feed importer can mark a network coupon as reviewed.
create or replace function public.replace_source_coupons(p_source text, p_rows jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into public.coupons (source,external_id,store,title,code,url,expires_at,region,image_url,active,sort,verified_at)
  select p_source,r.external_id,left(r.store,80),left(r.title,200),nullif(left(r.code,60),''),
         r.url,r.expires_at,nullif(r.region,''),r.image_url,true,100,now()
    from jsonb_to_recordset(p_rows) as r(external_id text,store text,title text,code text,url text,
      expires_at timestamptz,region text,image_url text)
    where r.external_id is not null and coalesce(r.title,'') <> '' and coalesce(r.store,'') <> ''
      and (r.expires_at is null or r.expires_at > now()) and r.url like 'https://%'
  on conflict (source,external_id) where source is not null do update
    set store=excluded.store,title=excluded.title,code=excluded.code,url=excluded.url,expires_at=excluded.expires_at,
        region=excluded.region,image_url=excluded.image_url,active=true,verified_at=excluded.verified_at;
  get diagnostics n = row_count;
  update public.coupons set active=false where source=p_source and active
    and external_id not in (select r.external_id from jsonb_to_recordset(p_rows) as r(external_id text));
  return n;
end; $$;
revoke all on function public.replace_source_coupons(text,jsonb) from public,anon,authenticated;
grant execute on function public.replace_source_coupons(text,jsonb) to service_role;
