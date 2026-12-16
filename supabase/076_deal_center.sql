-- No changes to coupon records. Sheet import and notification subscriptions only.
alter table public.external_products add column if not exists flash_sale boolean not null default false;
create table if not exists public.deal_subscriptions(
 user_id uuid primary key references public.profiles(id) on delete cascade,
 market text not null check(market in ('EG','SA','AE','US','GB','KW','QA','JO')),
 lang text not null check(lang in ('ar','en'))
);
alter table public.deal_subscriptions enable row level security;
revoke all on public.deal_subscriptions from public,anon,authenticated;
grant select,insert,update,delete on public.deal_subscriptions to authenticated;
drop policy if exists own_subscription on public.deal_subscriptions;
create policy own_subscription on public.deal_subscriptions for all to authenticated
 using (auth.uid()=user_id) with check(auth.uid()=user_id);

create or replace function public.refresh_sheet_snapshot(p_offers jsonb)
returns void language plpgsql security definer set search_path=pg_catalog,public as $$
declare fresh text[];
begin
 perform pg_advisory_xact_lock(761006);
 if not exists(select 1 from public.auto_deal_sources where id='offers_sheet' and enabled and configured) then return; end if;
 select array_agg(distinct v->>'currency') into fresh from jsonb_array_elements(p_offers) v
 where (v->>'expires_at')::timestamptz>now() and not exists(
 select 1 from public.external_products p where p.provider='auto-deals:offers_sheet' and p.product_url=v->>'product_url');
 perform public.replace_auto_deals('offers_sheet',p_offers);
 update public.external_products p set flash_sale=coalesce((r->>'flash_sale')::boolean,false)
 from jsonb_array_elements(p_offers) r where p.provider='auto-deals:offers_sheet' and p.product_url=r->>'product_url'
 and p.flash_sale is distinct from coalesce((r->>'flash_sale')::boolean,false);
 insert into public.notifications(user_id,title,body,data,group_key)
 select s.user_id,case when s.lang='ar' then 'صفقات جديدة' else 'New deals' end,
 case when s.lang='ar' then 'شوف أحدث عروض المتاجر في بلدك' else 'See the latest offers in your market' end,
 '{"type":"sheet_deals"}'::jsonb,'sheet-deals'
 from public.deal_subscriptions s where
 (case market when 'EG' then 'EGP' when 'SA' then 'SAR' when 'AE' then 'AED' when 'US' then 'USD' when 'GB' then 'GBP' when 'KW' then 'KWD' when 'QA' then 'QAR' when 'JO' then 'JOD' end)=any(fresh)
 and not exists(select 1 from public.notifications n where n.user_id=s.user_id and n.group_key='sheet-deals' and n.created_at>now()-interval '6 hours');
end $$;
revoke all on function public.refresh_sheet_snapshot(jsonb) from public,anon,authenticated;
grant execute on function public.refresh_sheet_snapshot(jsonb) to service_role;

create or replace function public.admin_deal_breakdown()
returns jsonb language plpgsql stable security definer set search_path=pg_catalog,public as $$
begin
 perform private.assert_admin();
 return (with counts as (
 select p.source,p.id,p.title,count(*) as clicks from public.auto_deal_clicks c join public.external_products p on p.id=c.product_id
 where c.clicked_on >= (now() at time zone 'UTC')::date-6 group by p.source,p.id,p.title)
 select jsonb_build_object('stores',coalesce((select jsonb_agg(t) from (select source,sum(clicks) clicks from counts group by source order by clicks desc) t),'[]'),
 'products',coalesce((select jsonb_agg(t) from (select * from counts order by clicks desc) t),'[]')));
end $$;
revoke all on function public.admin_deal_breakdown() from public,anon;
grant execute on function public.admin_deal_breakdown() to authenticated;
update public.external_products set flash_sale=true where provider='auto-deals:offers_sheet'
 and expires_at='2026-12-17 11:00:00+02' and product_url in ('https://jmia.io/BkIZcg6','https://jmia.io/4vjUOS6','https://jmia.io/gPkCzOL','https://jmia.io/JWO8ajL','https://jmia.io/qla9nxN','https://jmia.io/WFg5QiM','https://jmia.io/tO08KXl','https://jmia.io/yURRO3Q','https://jmia.io/3iwZLgH');
select (select count(*) from public.external_products where provider='auto-deals:offers_sheet' and flash_sale and expires_at>now()) as active_flash, count(*) as preserved_coupons from public.coupons;
