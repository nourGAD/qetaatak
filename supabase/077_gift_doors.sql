-- Record entry stage once. Never infer a new welcome gift from a logout.
create table if not exists private.door_entry (
 user_id uuid primary key references public.profiles(id) on delete cascade,
 first_stage text not null check(first_stage in ('welcome','phone','social'))
);
alter table private.door_entry enable row level security;
revoke all on private.door_entry from public, anon, authenticated;
create table if not exists private.door_gifts (
 user_id uuid references public.profiles(id) on delete cascade,
 stage text check(stage in ('welcome','phone','social')),
 door smallint not null check(door between 1 and 3),
 points integer not null default 10 check(points=10),
 granted_at timestamptz not null default now(),
 primary key(user_id,stage)
);
alter table private.door_gifts enable row level security;
revoke all on private.door_gifts from public, anon, authenticated;

-- Snapshot only on first installation. A rerun cannot turn new accounts into old ones.
do $$
begin
 if to_regprocedure('public.door_status()') is null then
   insert into private.door_entry(user_id,first_stage)
   select id,case when has_phone then 'social' else 'phone' end from public.profiles
   on conflict do nothing;
 end if;
end $$;

create or replace function private.points_of(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  with c as (
    select
      (select count(*) from public.listings l where l.seller_id = p_user and l.status in ('active', 'reserved', 'sold'))::int as listings,
      (select count(*) from public.profile_private r where r.referred_by = p_user)::int as invites,
      (select coalesce(phone_verified, false) from public.profiles where id = p_user) as phone_ok,
      (select count(*) from public.seller_reviews v where v.seller_id = p_user)::int as reviews,
      (select count(*) from public.social_follows f where f.user_id = p_user)::int as follows
  )
  select jsonb_build_object(
    'listings', listings, 'invites', invites, 'phone_verified', phone_ok, 'reviews', reviews, 'follows', follows,
    'followed', coalesce((select jsonb_agg(platform) from public.social_follows where user_id = p_user), '[]'::jsonb),
    'door_points', (select coalesce(sum(points),0) from private.door_gifts where user_id=p_user),
    'points', (select coalesce(sum(points),0) from private.door_gifts where user_id=p_user) + listings * 10 + invites * 50 + (case when phone_ok then 20 else 0 end) + reviews * 5 + follows * 10,
    'claimed', coalesce((select jsonb_agg(reward) from public.reward_claims where user_id = p_user), '[]'::jsonb))
  from c;
$$;

create or replace function public.door_status()
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 u uuid:=auth.uid(); initial text; step text; has_num boolean; verified boolean; history jsonb;
begin
 if u is null then raise exception 'login'; end if;
 select coalesce(p.has_phone,false),coalesce(p.phone_verified,false),coalesce(e.first_stage,'welcome')
 into strict has_num,verified,initial from public.profiles p left join private.door_entry e on e.user_id=p.id where p.id=u;
 select coalesce(jsonb_object_agg(stage,jsonb_build_object('points',points,'door',door,'at',granted_at)),'{}'::jsonb)
 into history from private.door_gifts where user_id=u;
 step:=case
 when initial='welcome' and not (history ? 'welcome') then 'welcome'
 when initial<>'social' and not (history ? 'phone') then 'phone'
 when not (history ? 'social') then 'social'
 else 'done' end;
 return jsonb_build_object('stage',step,'hasPhone',has_num,'verified',verified,'history',history,
 'ready',case step when 'welcome' then true when 'phone' then verified and has_num
 when 'social' then has_num and exists(select 1 from public.social_follows where user_id=u)
 else false end);
end $$;
revoke all on function public.door_status() from public,anon;
grant execute on function public.door_status() to authenticated;

create or replace function public.open_gift_door(p_stage text,p_door int,p_ack boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); state jsonb; prize private.door_gifts%rowtype; fresh boolean:=false;
begin
 if u is null or p_door is null or p_door not between 1 and 3 or p_stage is null then raise exception 'bad_request'; end if;
 perform 1 from public.profiles where id=u for update;
 select * into prize from private.door_gifts where user_id=u and stage=p_stage;
 if not found then
   state:=public.door_status();
   if (p_stage='social' and p_ack is not true) or state->>'stage' is distinct from p_stage or (state->>'ready')::boolean is not true then raise exception 'not_eligible'; end if;
   insert into private.door_gifts(user_id,stage,door) values(u,p_stage,p_door) returning * into prize;
   fresh:=true;
 end if;
 return jsonb_build_object('new',fresh,'door',prize.door,'points',prize.points,'balance',private.points_of(u)->'points');
end $$;
revoke all on function public.open_gift_door(text,int,boolean) from public,anon;
grant execute on function public.open_gift_door(text,int,boolean) to authenticated;
select 'gift_doors_installed' as result;
