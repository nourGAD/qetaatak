-- 081: congratulate people (push + email, in their language) when they reach a rank,
-- get verified, verify their phone or become a store. Each milestone is sent once. Safe to rerun.
create table if not exists private.milestones_sent (
  user_id   uuid not null references public.profiles(id) on delete cascade,
  milestone text not null,
  sent_at   timestamptz not null default now(),
  primary key (user_id, milestone)
);
revoke all on private.milestones_sent from public, anon, authenticated;

-- Record once; tell notify only the first time.
create or replace function private.reach_milestone(p_user uuid, p_milestone text, p_notify boolean default true)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  insert into private.milestones_sent (user_id, milestone) values (p_user, p_milestone) on conflict do nothing;
  if not found then return false; end if;
  if p_notify then
    perform private.call_notify(jsonb_build_object('type', 'milestone', 'user_id', p_user, 'milestone', p_milestone));
  end if;
  return true;
end $$;
revoke all on function private.reach_milestone(uuid, text, boolean) from public, anon, authenticated;

-- Verified / phone / store: the moment the flag turns on.
create or replace function private.profile_milestones()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.verified and not coalesce(old.verified, false) then perform private.reach_milestone(new.id, 'verified'); end if;
  if new.phone_verified and not coalesce(old.phone_verified, false) then perform private.reach_milestone(new.id, 'phone'); end if;
  if new.is_store and not coalesce(old.is_store, false) then perform private.reach_milestone(new.id, 'store'); end if;
  return new;
end $$;
drop trigger if exists profile_milestones on public.profiles;
create trigger profile_milestones after update of verified, phone_verified, is_store on public.profiles
for each row execute function private.profile_milestones();

-- Ranks: points come from many places, so check every 15 minutes. Only the highest new rank is
-- announced; lower ranks reached at the same time are recorded quietly.
create or replace function private.check_ranks()
returns int language plpgsql security definer set search_path = public as $$
declare r record; pts int; ranks text[] := array['bronze', 'silver', 'gold', 'partner'];
  needs int[] := array[100, 300, 700, 1500]; i int; top int; n int := 0;
begin
  for r in select p.id from public.profiles p where not coalesce(p.is_banned, false) loop
    pts := coalesce((private.points_of(r.id) ->> 'points')::int, 0);
    if pts < 100 then continue; end if;
    top := 0;
    for i in 1..4 loop if pts >= needs[i] then top := i; end if; end loop;
    for i in 1..top loop
      if private.reach_milestone(r.id, ranks[i], i = top) and i = top then n := n + 1; end if;
    end loop;
  end loop;
  return n;
end $$;
revoke all on function private.check_ranks() from public, anon, authenticated;

do $$ begin
  perform cron.unschedule('rank-milestones') where exists (select 1 from cron.job where jobname = 'rank-milestones');
  perform cron.schedule('rank-milestones', '*/15 * * * *', $c$select private.check_ranks()$c$);
end $$;

-- People who already verified or became a store before today: record quietly (no late congratulations).
insert into private.milestones_sent (user_id, milestone)
select id, 'verified' from public.profiles where verified
union all select id, 'phone' from public.profiles where phone_verified
union all select id, 'store' from public.profiles where is_store
on conflict do nothing;

select (select count(*) from private.milestones_sent) as recorded,
       (select count(*) from public.profiles p where coalesce((private.points_of(p.id) ->> 'points')::int, 0) >= 100) as ranked_users;
