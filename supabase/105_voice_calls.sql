-- In-app voice calls (WebRTC): call rows carry the offer/answer, call_ice the network candidates. Safe to rerun.

create table if not exists public.calls (
  id          uuid primary key default gen_random_uuid(),
  caller_id   uuid not null references public.profiles(id) on delete cascade,
  callee_id   uuid not null references public.profiles(id) on delete cascade,
  listing_id  bigint references public.listings(id) on delete set null,
  status      text not null default 'ringing' check (status in ('ringing', 'accepted', 'declined', 'ended', 'missed', 'busy')),
  offer       jsonb,
  answer      jsonb,
  created_at  timestamptz not null default now(),
  answered_at timestamptz,
  ended_at    timestamptz
);
create index if not exists calls_callee_idx on public.calls (callee_id, created_at desc);
create index if not exists calls_caller_idx on public.calls (caller_id, created_at desc);

create table if not exists public.call_ice (
  id         bigserial primary key,
  call_id    uuid not null references public.calls(id) on delete cascade,
  sender_id  uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  candidate  jsonb not null,
  created_at timestamptz not null default now()
);
create index if not exists call_ice_call_idx on public.call_ice (call_id, id);

alter table public.calls enable row level security;
alter table public.call_ice enable row level security;
revoke all on public.calls, public.call_ice from anon, authenticated;
grant select on public.calls to authenticated;
grant select on public.call_ice to authenticated;
grant insert (call_id, candidate) on public.call_ice to authenticated;
grant usage on sequence public.call_ice_id_seq to authenticated;
grant all on public.calls, public.call_ice to service_role;

drop policy if exists "calls mine" on public.calls;
create policy "calls mine" on public.calls for select to authenticated using (auth.uid() in (caller_id, callee_id));
drop policy if exists "ice read" on public.call_ice;
create policy "ice read" on public.call_ice for select to authenticated using (
  exists (select 1 from public.calls c where c.id = call_id and auth.uid() in (c.caller_id, c.callee_id)));
drop policy if exists "ice insert" on public.call_ice;
create policy "ice insert" on public.call_ice for insert to authenticated with check (
  sender_id = auth.uid() and exists (select 1 from public.calls c where c.id = call_id
    and auth.uid() in (c.caller_id, c.callee_id) and c.status in ('ringing', 'accepted')));

do $$
begin
  begin alter publication supabase_realtime add table public.calls; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.call_ice; exception when duplicate_object then null; end;
end $$;

-- Start a call: only to someone you have a chat with, or the seller of a live ad; not if blocked; 20 an hour.
create or replace function public.start_call(p_callee uuid, p_listing bigint, p_offer jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); cid uuid; caller_name text; caller_avatar text;
begin
  if me is null then raise exception 'permission denied' using errcode = '42501'; end if;
  if p_callee is null or p_callee = me then raise exception 'bad_callee'; end if;
  if exists (select 1 from public.profiles where id = me and is_banned) then raise exception 'banned' using errcode = '42501'; end if;
  if exists (select 1 from public.user_blocks where (blocker_id = p_callee and blocked_id = me) or (blocker_id = me and blocked_id = p_callee)) then
    raise exception 'call_blocked';
  end if;
  if not (exists (select 1 from public.conversations c where (c.buyer_id = me and c.seller_id = p_callee) or (c.buyer_id = p_callee and c.seller_id = me))
          or exists (select 1 from public.listings l where l.id = p_listing and l.seller_id = p_callee and l.status in ('active', 'reserved'))) then
    raise exception 'call_not_allowed';
  end if;
  if not public.take_rate('call:' || me, 20, 3600) then raise exception 'rate_limited'; end if;
  -- Old unanswered calls are closed; the callee already on a call gets "busy".
  update public.calls set status = 'missed', ended_at = now() where status = 'ringing' and created_at < now() - interval '60 seconds';
  update public.calls set status = 'ended', ended_at = now() where status = 'accepted' and answered_at < now() - interval '3 hours';
  insert into public.calls (caller_id, callee_id, listing_id, offer,
                            status, ended_at)
  values (me, p_callee, p_listing, p_offer,
          case when exists (select 1 from public.calls x where p_callee in (x.caller_id, x.callee_id) and x.status in ('ringing', 'accepted'))
               then 'busy' else 'ringing' end,
          case when exists (select 1 from public.calls x where p_callee in (x.caller_id, x.callee_id) and x.status in ('ringing', 'accepted'))
               then now() end)
  returning id into cid;
  if (select status from public.calls where id = cid) = 'ringing' then
    select coalesce(nullif(store_name, ''), name), avatar_url into caller_name, caller_avatar from public.profiles where id = me;
    perform private.call_notify(jsonb_build_object('type', 'call', 'call_id', cid, 'user_id', p_callee,
      'name', coalesce(caller_name, ''), 'avatar', coalesce(caller_avatar, '')));
  end if;
  return cid;
end; $$;

create or replace function public.answer_call(p_id uuid, p_answer jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.calls set status = 'accepted', answer = p_answer, answered_at = now()
   where id = p_id and callee_id = auth.uid() and status = 'ringing';
  if not found then raise exception 'call_over'; end if;
end; $$;

create or replace function public.end_call(p_id uuid, p_status text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.calls; final text;
begin
  select * into c from public.calls where id = p_id and auth.uid() in (caller_id, callee_id);
  if c.id is null or c.status not in ('ringing', 'accepted') then return; end if;
  final := case
    when c.status = 'accepted' then 'ended'
    when p_status = 'declined' and auth.uid() = c.callee_id then 'declined'
    when p_status = 'missed' then 'missed'
    else 'missed' end;
  update public.calls set status = final, ended_at = now() where id = p_id;
  if final = 'missed' then
    perform private.call_notify(jsonb_build_object('type', 'call_missed', 'call_id', p_id, 'user_id', c.callee_id, 'caller', c.caller_id));
  end if;
end; $$;

revoke all on function public.start_call(uuid, bigint, jsonb), public.answer_call(uuid, jsonb), public.end_call(uuid, text) from public, anon;
grant execute on function public.start_call(uuid, bigint, jsonb), public.answer_call(uuid, jsonb), public.end_call(uuid, text) to authenticated;

-- Old ICE rows are useless after a call: clean them daily.
do $$
begin
  perform cron.unschedule('call-ice-cleanup') where exists (select 1 from cron.job where jobname = 'call-ice-cleanup');
  perform cron.schedule('call-ice-cleanup', '17 3 * * *',
    $c$delete from public.call_ice where created_at < now() - interval '1 day'; update public.calls set offer = null, answer = null where created_at < now() - interval '1 day' and offer is not null$c$);
end $$;

select json_build_object('calls', to_regclass('public.calls') is not null,
  'realtime', (select count(*) from pg_publication_tables where pubname = 'supabase_realtime' and tablename in ('calls', 'call_ice')));
