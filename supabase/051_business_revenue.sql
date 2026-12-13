-- Private business dashboard and manual receipt ledger. No payment processing.
create or replace function public.my_store_metrics()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'views',coalesce(sum(views),0),
    'active',count(*) filter(where status in ('active','reserved')),
    'sold',count(*) filter(where status='sold'),
    'pending',count(*) filter(where status='pending'),
    'featured',count(*) filter(where status in ('active','reserved') and featured_until>now())
  ) from public.listings where seller_id=auth.uid();
$$;
revoke all on function public.my_store_metrics() from public,anon;
grant execute on function public.my_store_metrics() to authenticated;

-- Clients must not submit an already approved paid request or forge its date.
drop policy if exists "feature requests own insert" on public.feature_requests;
create policy "feature requests own insert" on public.feature_requests for insert to authenticated
  with check (user_id=auth.uid() and status='pending'
    and exists(select 1 from public.listings l where l.id=listing_id and l.seller_id=auth.uid()));
drop policy if exists "store requests own insert" on public.store_requests;
create policy "store requests own insert" on public.store_requests for insert to authenticated
  with check (user_id=auth.uid() and status='pending');
revoke insert on public.feature_requests, public.store_requests from authenticated;
grant insert(listing_id,user_id,days) on public.feature_requests to authenticated;
grant insert(user_id,store_name,months) on public.store_requests to authenticated;

create table if not exists public.manual_revenue (
  id bigint generated always as identity primary key,
  kind text not null check(kind in ('store','featured','banner','affiliate')),
  amount numeric(12,2) not null check(amount>0),
  reference text not null check(char_length(reference) between 3 and 100),
  recorded_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  voided_at timestamptz,
  voided_by uuid references public.profiles(id) on delete set null
);
create unique index if not exists manual_revenue_reference on public.manual_revenue(lower(reference)) where voided_at is null;
alter table public.manual_revenue enable row level security;
revoke all on public.manual_revenue from public,anon,authenticated;

create or replace function public.admin_record_revenue(p_kind text,p_amount numeric,p_reference text)
returns void language plpgsql security definer set search_path=public as $$
begin
  perform private.assert_admin();
  if p_kind is null or p_kind not in ('store','featured','banner','affiliate')
    or p_amount is null or p_amount::text in ('NaN','Infinity','-Infinity') or p_amount<0.01 or p_amount>10000000
    or p_reference is null or char_length(trim(p_reference)) not between 3 and 100
  then raise exception 'invalid_receipt'; end if;
  insert into manual_revenue(kind,amount,reference,recorded_by)
  values(p_kind,p_amount,trim(p_reference),auth.uid());
end $$;
create or replace function public.admin_void_revenue(p_id bigint)
returns void language plpgsql security definer set search_path=public as $$
begin
  perform private.assert_admin();
  update manual_revenue set voided_at=now(),voided_by=auth.uid() where id=p_id and voided_at is null;
end $$;
create or replace function public.admin_revenue()
returns jsonb language plpgsql stable security definer set search_path=public as $$
begin
  perform private.assert_admin();
  return jsonb_build_object(
    'total', (select coalesce(sum(amount),0) from manual_revenue where voided_at is null),
    'month', (select coalesce(sum(amount),0) from manual_revenue where voided_at is null and created_at >= now()-interval '30 days'),
    'by_kind', (select coalesce(jsonb_object_agg(kind,amount),'{}'::jsonb) from
      (select kind,sum(amount) amount from manual_revenue where voided_at is null group by kind) s),
    'entries', (select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc),'[]'::jsonb) from
      (select id,kind,amount,reference,created_at,voided_at from manual_revenue order by created_at desc limit 50) r)
  );
end $$;
revoke all on function public.admin_record_revenue(text,numeric,text),public.admin_void_revenue(bigint),public.admin_revenue() from public,anon;
grant execute on function public.admin_record_revenue(text,numeric,text),public.admin_void_revenue(bigint),public.admin_revenue() to authenticated;
