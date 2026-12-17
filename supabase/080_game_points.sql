-- Points for browser game results saved to the account (after the "sign in and get your gift" prompt).
-- Change the two numbers in private.game_points_rule() to change the reward. Safe to run twice.
create table if not exists private.game_points (
 user_id uuid references public.profiles(id) on delete cascade,
 day date not null,
 games integer not null default 0 check(games>=0),
 points integer not null default 0 check(points>=0),
 primary key(user_id,day)
);
alter table private.game_points enable row level security;
revoke all on private.game_points from public,anon,authenticated;

-- (points per saved game, saved games that earn points per Cairo day)
create or replace function private.game_points_rule(out per_game int, out per_day int)
language sql immutable set search_path='' as $$ select 1, 5 $$;
revoke all on function private.game_points_rule() from public,anon,authenticated;

create or replace function public.claim_game_points(p_game text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); d date:=public.gift_today(); r record; n int; added int:=0;
begin
 if u is null then raise exception 'login'; end if;
 if p_game is null or p_game not in ('race','build','dash','soccer','speedball','bowling') then raise exception 'bad_request'; end if;
 select * into r from private.game_points_rule();
 insert into private.game_points(user_id,day) values(u,d) on conflict do nothing;
 update private.game_points set games=games+1, points=points+r.per_game
  where user_id=u and day=d and games<r.per_day returning games into n;
 if found then added:=r.per_game; else select games into n from private.game_points where user_id=u and day=d; end if;
 return jsonb_build_object('added',added,'today',n,'max',r.per_day,'balance',private.points_of(u)->'points');
end $$;
revoke all on function public.claim_game_points(text) from public,anon;
grant execute on function public.claim_game_points(text) to authenticated;

-- Same as 078, plus game_points in the total.
create or replace function private.points_of(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  with c as (
    select
      (select count(*) from public.listings l where l.seller_id = p_user and l.status in ('active', 'reserved', 'sold'))::int as listings,
      (select count(*) from public.profile_private r where r.referred_by = p_user)::int as invites,
      (select coalesce(phone_verified, false) from public.profiles where id = p_user) as phone_ok,
      (select count(*) from public.seller_reviews v where v.seller_id = p_user)::int as reviews,
      (select count(*) from public.social_follows f where f.user_id = p_user)::int as follows,
      (select coalesce(sum(points),0) from private.game_points where user_id = p_user)::int as games
  )
  select jsonb_build_object(
    'listings', listings, 'invites', invites, 'phone_verified', phone_ok, 'reviews', reviews, 'follows', follows,
    'followed', coalesce((select jsonb_agg(platform) from public.social_follows where user_id = p_user), '[]'::jsonb),
    'door_points', (select coalesce(sum(points),0) from private.door_gifts where user_id=p_user),
    'streak_points', (select coalesce(sum(bonus),0) from private.door_days where user_id=p_user),
    'game_points', games,
    'points', (select coalesce(sum(bonus),0) from private.door_days where user_id=p_user) + (select coalesce(sum(points),0) from private.door_gifts where user_id=p_user) + listings * 10 + invites * 50 + (case when phone_ok then 20 else 0 end) + reviews * 5 + follows * 10 + games,
    'claimed', coalesce((select jsonb_agg(reward) from public.reward_claims where user_id = p_user), '[]'::jsonb))
  from c;
$$;
select 'game_points_ready' as result;
