-- Admin follow-up page: users by country, calls made, and the state of paid / limited services. Safe to rerun.

-- Last result of each outside service (Gemini, Serper…), written by the edge functions.
create table if not exists public.app_status (
  key        text primary key,
  ok         boolean not null,
  detail     text,
  updated_at timestamptz not null default now()
);
alter table public.app_status enable row level security;
revoke all on public.app_status from anon, authenticated;
grant all on public.app_status to service_role;

create or replace function public.admin_insights()
returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb;
begin
  perform private.assert_admin();
  select jsonb_build_object(
    -- Countries: the profile's country, else the country of the user's devices; visitors' devices too.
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
        'minutes', round(coalesce(sum(extract(epoch from (ended_at - coalesce(connected_at, answered_at)))) filter (where answered_at is not null and ended_at is not null), 0) / 60.0, 1))
      from public.calls where created_at > now() - interval '7 days'),
    'calls', (select coalesce(jsonb_agg(jsonb_build_object(
        'at', c.created_at, 'status', c.status,
        'caller', coalesce(nullif(a.store_name, ''), a.name), 'callee', coalesce(nullif(b.store_name, ''), b.name),
        'secs', case when c.answered_at is not null and c.ended_at is not null
                     then extract(epoch from (c.ended_at - coalesce(c.connected_at, c.answered_at)))::int end,
        'connected', c.connected_at is not null,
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
revoke all on function public.admin_insights() from public, anon;
grant execute on function public.admin_insights() to authenticated;

select json_build_object('ok', to_regclass('public.app_status') is not null);
