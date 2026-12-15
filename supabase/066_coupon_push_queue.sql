-- One queued notification per newly published coupon and language. No historical backfill.
create table if not exists private.coupon_push_queue (
  coupon_id bigint not null references public.coupons(id) on delete cascade,
  lang text not null check (lang in ('ar','en')),
  queued_at timestamptz not null default now(),
  claimed_at timestamptz,
  sent_at timestamptz,
  attempts integer not null default 0,
  primary key(coupon_id, lang)
);
alter table private.coupon_push_queue enable row level security;
revoke all on private.coupon_push_queue from public, anon, authenticated;
create index if not exists coupon_push_pending_idx
  on private.coupon_push_queue(lang, queued_at) where sent_at is null;

create or replace function private.queue_coupon_push()
returns trigger language plpgsql security definer set search_path = pg_catalog, private as $$
begin
  if tg_op = 'UPDATE' then
    if old.active and nullif(btrim(old.code), '') is not null then return null; end if;
  end if;
  if new.active and nullif(btrim(new.code), '') is not null
    and (new.expires_at is null or new.expires_at > now()) then
    insert into private.coupon_push_queue(coupon_id, lang)
    values (new.id, 'ar'), (new.id, 'en') on conflict do nothing;
  end if;
  return null;
end; $$;
revoke all on function private.queue_coupon_push() from public, anon, authenticated;
drop trigger if exists qetaatak_coupon_push on public.coupons;
create trigger qetaatak_coupon_push after insert or update of active, code on public.coupons
for each row execute function private.queue_coupon_push();

create or replace function public.claim_coupon_push(p_lang text)
returns bigint[] language sql security definer set search_path = pg_catalog, private as $$
  with picked as (
    select q.coupon_id, q.lang from private.coupon_push_queue q
    join public.coupons c on c.id = q.coupon_id
    where q.lang = p_lang and q.sent_at is null and q.attempts < 3
      and q.queued_at > now() - interval '24 hours'
      and (q.claimed_at is null or q.claimed_at < now() - interval '30 minutes')
      and c.active and nullif(btrim(c.code), '') is not null
      and (c.expires_at is null or c.expires_at > now())
    order by q.queued_at limit 500 for update of q skip locked
  ), claimed as (
    update private.coupon_push_queue q set claimed_at = now(), attempts = q.attempts + 1
    from picked p where q.coupon_id = p.coupon_id and q.lang = p.lang
    returning q.coupon_id
  )
  select coalesce(array_agg(coupon_id), '{}'::bigint[]) from claimed;
$$;

create or replace function public.finish_coupon_push(p_lang text, p_ids bigint[], p_sent boolean)
returns void language sql security definer set search_path = pg_catalog, private as $$
  update private.coupon_push_queue set
    sent_at = case when p_sent then now() else null end,
    claimed_at = null
  where lang = p_lang and coupon_id = any(p_ids) and sent_at is null and claimed_at is not null;
$$;
revoke all on function public.claim_coupon_push(text) from public, anon, authenticated;
revoke all on function public.finish_coupon_push(text,bigint[],boolean) from public, anon, authenticated;
grant execute on function public.claim_coupon_push(text) to service_role;
grant execute on function public.finish_coupon_push(text,bigint[],boolean) to service_role;

-- Batch new codes into at most one notification per language each run.
do $$ begin
  perform cron.unschedule('coupon-push') where exists (select 1 from cron.job where jobname = 'coupon-push');
  perform cron.schedule('coupon-push', '*/15 * * * *',
    'select private.call_notify(''{"type":"coupon_push"}''::jsonb)');
end $$;
