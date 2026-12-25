-- Calls: a log of every step (created, push sent, reached the phone, ring screen shown or blocked, answered…).
-- Tells "push never reached the phone" apart from "reached it but didn't ring". Safe to rerun.
alter table public.calls add column if not exists delivered_at timestamptz;
alter table public.calls add column if not exists ring_error text;

-- Every step of a call, for the admin monitor: created → push → delivered → shown / failed → answered…
create table if not exists public.call_events (
  id       bigserial primary key,
  call_id  uuid not null references public.calls(id) on delete cascade,
  stage    text not null,
  detail   text,
  at       timestamptz not null default now()
);
create index if not exists call_events_call on public.call_events (call_id, id);
alter table public.call_events enable row level security;
revoke all on public.call_events from anon, authenticated;

-- The phone reports a step (the background isolate has no login, so the call id — a random uuid — is the key).
create or replace function public.call_log(p_call uuid, p_stage text, p_detail text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_stage !~ '^[a-z_]{2,30}$' then return; end if;
  if not exists (select 1 from public.calls where id = p_call and created_at > now() - interval '10 minutes') then return; end if;
  if (select count(*) from public.call_events where call_id = p_call) >= 40 then return; end if;
  insert into public.call_events (call_id, stage, detail) values (p_call, p_stage, left(p_detail, 300));
  if p_stage in ('delivered', 'inapp_shown', 'callkit_shown') then
    update public.calls set delivered_at = coalesce(delivered_at, now()) where id = p_call;
  end if;
  if p_stage like '%failed%' then
    update public.calls set ring_error = left(p_stage || ': ' || coalesce(p_detail, ''), 300) where id = p_call;
  end if;
end; $$;
revoke all on function public.call_log(uuid, text, text) from public;
grant execute on function public.call_log(uuid, text, text) to anon, authenticated;
drop function if exists public.call_ring_ack(uuid, text);

-- Server-side steps: the call row is created / ends.
create or replace function private.call_event_trg() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    insert into public.call_events (call_id, stage, detail) values (new.id, 'created', null);
  elsif new.status is distinct from old.status then
    insert into public.call_events (call_id, stage, detail) values (new.id, new.status, null);
  end if;
  return new;
end; $$;
drop trigger if exists call_events_trg on public.calls;
create trigger call_events_trg after insert or update of status on public.calls
  for each row execute function private.call_event_trg();

-- Admin monitor: show delivery per call.
create or replace function public.admin_insights()
returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb;
begin
  perform private.assert_admin();
  select jsonb_build_object(
    'users_by_country', (select coalesce(jsonb_agg(jsonb_build_object('c', c, 'n', n) order by n desc), '[]'::jsonb) from (
        select coalesce(nullif(p.country, ''), (select d.country from public.app_devices d where d.user_id = p.id and d.country is not null
                                               order by d.last_seen desc nulls last limit 1), '??') as c, count(*) as n
          from public.profiles p group by 1) x),
    'devices_by_country', (select coalesce(jsonb_agg(jsonb_build_object('c', c, 'n', n) order by n desc), '[]'::jsonb) from (
        select coalesce(nullif(country, ''), '??') as c, count(*) as n from public.app_devices group by 1) x),
    'calls_7d', (select jsonb_build_object(
        'total', count(*),
        'answered', count(*) filter (where answered_at is not null),
        'connected', count(*) filter (where connected_at is not null),
        'missed', count(*) filter (where status = 'missed'),
        'declined', count(*) filter (where status = 'declined'),
        'busy', count(*) filter (where status = 'busy'),
        'delivered', count(*) filter (where delivered_at is not null),
        'minutes', round(coalesce(sum(extract(epoch from (ended_at - coalesce(connected_at, answered_at)))) filter (where answered_at is not null and ended_at is not null), 0) / 60.0, 1))
      from public.calls where created_at > now() - interval '7 days'),
    'calls', (select coalesce(jsonb_agg(jsonb_build_object(
        'at', c.created_at, 'status', c.status,
        'caller', coalesce(nullif(a.store_name, ''), a.name), 'callee', coalesce(nullif(b.store_name, ''), b.name),
        'secs', case when c.answered_at is not null and c.ended_at is not null
                     then extract(epoch from (c.ended_at - coalesce(c.connected_at, c.answered_at)))::int end,
        'connected', c.connected_at is not null,
        'delivered', c.delivered_at is not null,
        'ring_error', c.ring_error,
        'callee_devices', (select count(*) from public.device_tokens t where t.user_id = c.callee_id),
        'steps', (select string_agg(e.stage || coalesce(' (' || e.detail || ')', '') || ' +' || round(extract(epoch from e.at - c.created_at))::int || 's', ' → ' order by e.id)
                    from public.call_events e where e.call_id = c.id),
        'listing', l.title) order by c.created_at desc), '[]'::jsonb)
      from (select * from public.calls order by created_at desc limit 40) c
      left join public.profiles a on a.id = c.caller_id
      left join public.profiles b on b.id = c.callee_id
      left join public.listings l on l.id = c.listing_id),
    'services', (select coalesce(jsonb_agg(jsonb_build_object('key', key, 'ok', ok, 'detail', detail, 'at', updated_at) order by key), '[]'::jsonb)
      from public.app_status),
    'errors_24h', (select count(*) from public.app_errors where created_at > now() - interval '1 day'),
    'materials_at', (select max(updated_at) from public.material_prices where price is not null),
    'push_devices', (select count(distinct user_id) from public.device_tokens)
  ) into r;
  return r;
end; $$;

select json_build_object('ok', (select count(*) from information_schema.columns where table_name = 'calls' and column_name = 'delivered_at'));
