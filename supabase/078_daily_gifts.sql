create table if not exists private.door_days (
 user_id uuid references public.profiles(id) on delete cascade,
 day date not null,
 streak integer not null check(streak>0),
 shown boolean not null default false,
 bonus integer not null default 0 check(bonus in (0,30)),
 primary key(user_id,day)
);
alter table private.door_days enable row level security;
revoke all on private.door_days from public,anon,authenticated;
create or replace function public.gift_today()
returns date language sql stable set search_path='' as $$
 select (now() at time zone 'Africa/Cairo')::date;
$$;
grant execute on function public.gift_today() to anon,authenticated;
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
    'streak_points', (select coalesce(sum(bonus),0) from private.door_days where user_id=p_user),
    'points', (select coalesce(sum(bonus),0) from private.door_days where user_id=p_user) + (select coalesce(sum(points),0) from private.door_gifts where user_id=p_user) + listings * 10 + invites * 50 + (case when phone_ok then 20 else 0 end) + reviews * 5 + follows * 10,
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
 'ready',case step when 'welcome' then true when 'phone' then has_num
 when 'social' then has_num and exists(select 1 from public.social_follows where user_id=u)
 else false end);
end $$;
revoke all on function public.door_status() from public,anon;
grant execute on function public.door_status() to authenticated;


create or replace function private.door_streak(previous_day date, previous_count int, today date)
returns int language sql immutable set search_path='' as $$
 select case when previous_day=today then previous_count when previous_day=today-1 then previous_count+1 else 1 end;
$$;
revoke all on function private.door_streak(date,int,date) from public,anon,authenticated;
create or replace function public.door_visit(p_show boolean default false)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); d date:=public.gift_today(); n int; b int; allowed boolean:=false; state jsonb;
begin
 if u is null then raise exception 'login'; end if;
 perform 1 from public.profiles where id=u for update;
 select streak,bonus into n,b from private.door_days where user_id=u and day=d;
 if not found then
   select private.door_streak(day,streak,d) into n from private.door_days
     where user_id=u and day<d order by day desc limit 1;
   n:=coalesce(n,1);
   b:=case when n%30=0 then 30 else 0 end;
   insert into private.door_days(user_id,day,streak,bonus) values(u,d,n,b);
 end if;
 state:=public.door_status();
 if p_show and state->>'stage'<>'done' and not exists(
   select 1 from private.door_gifts where user_id=u and (granted_at at time zone 'Africa/Cairo')::date=d
 ) then
   update private.door_days set shown=true where user_id=u and day=d and shown=false;
   allowed:=found;
 end if;
 return state || jsonb_build_object('day',d,'streak',n,'bonus',b,'allowed',allowed);
end $$;
revoke all on function public.door_visit(boolean) from public,anon;
grant execute on function public.door_visit(boolean) to authenticated;

create or replace function public.open_gift_door(p_stage text,p_door int,p_ack boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); state jsonb; prize private.door_gifts%rowtype; fresh boolean:=false;
begin
 if u is null or p_door is null or p_door not between 1 and 3 or p_stage is null then raise exception 'bad_request'; end if;
 perform 1 from public.profiles where id=u for update;
 select * into prize from private.door_gifts where user_id=u and stage=p_stage;
 if not found then
   if not exists(select 1 from private.door_days where user_id=u and day=public.gift_today() and shown)
      or exists(select 1 from private.door_gifts where user_id=u and (granted_at at time zone 'Africa/Cairo')::date=public.gift_today())
   then raise exception 'daily_limit'; end if;
   state:=public.door_status();
   if (p_stage='social' and p_ack is not true) or state->>'stage' is distinct from p_stage or (state->>'ready')::boolean is not true then raise exception 'not_eligible'; end if;
   insert into private.door_gifts(user_id,stage,door) values(u,p_stage,p_door) returning * into prize;
   fresh:=true;
 end if;
 return jsonb_build_object('new',fresh,'door',prize.door,'points',prize.points,'balance',private.points_of(u)->'points');
end $$;
revoke all on function public.open_gift_door(text,int,boolean) from public,anon;
grant execute on function public.open_gift_door(text,int,boolean) to authenticated;
do $$
declare n int:=0; total int:=0; last_day int;
begin
 for i in 1..62 loop
  if i=31 then continue; end if;
  n:=private.door_streak(current_date+last_day,n,current_date+i);
  if private.door_streak(current_date+i,n,current_date+i)<>n then raise exception 'repeat failed'; end if;
  if n%30=0 then total:=total+30; end if;
  if i=32 and n<>1 then raise exception 'reset failed'; end if;
  last_day:=i;
 end loop;
 if total<>60 then raise exception 'bonus failed'; end if;
end $$;
select public.gift_today() as cairo_day,'daily_gifts' as installed;
