-- 049: points for following Qetaatak's social accounts (once per platform), and profiles lock-down:
-- logged-in users could read every user's phone / is_admin / email_opt_out columns. The app gets its own
-- through my_account(), so those columns are now hidden from everyone.

revoke select (phone, email_opt_out, is_admin) on public.profiles from authenticated, anon;

-- ---------- Follow us for points ----------
create table if not exists public.social_follows (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  platform   text not null check (platform in ('facebook', 'instagram', 'tiktok', 'youtube')),
  created_at timestamptz not null default now(),
  primary key (user_id, platform)
);
alter table public.social_follows enable row level security;
revoke all on public.social_follows from anon, authenticated;

create or replace function public.claim_follow(p_platform text)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'login'; end if;
  if p_platform not in ('facebook', 'instagram', 'tiktok', 'youtube') then raise exception 'bad_platform'; end if;
  insert into public.social_follows (user_id, platform) values (auth.uid(), p_platform) on conflict do nothing;
  return found;
end; $$;
revoke all on function public.claim_follow(text) from public, anon;
grant execute on function public.claim_follow(text) to authenticated;

create or replace function private.points_of(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  with c as (
    select
      (select count(*) from public.listings l where l.seller_id = p_user and l.status <> 'removed')::int as listings,
      (select count(*) from public.profile_private r where r.referred_by = p_user)::int as invites,
      (select coalesce(phone_verified, false) from public.profiles where id = p_user) as phone_ok,
      (select count(*) from public.seller_reviews v where v.seller_id = p_user)::int as reviews,
      (select count(*) from public.social_follows f where f.user_id = p_user)::int as follows
  )
  select jsonb_build_object(
    'listings', listings, 'invites', invites, 'phone_verified', phone_ok, 'reviews', reviews, 'follows', follows,
    'followed', coalesce((select jsonb_agg(platform) from public.social_follows where user_id = p_user), '[]'::jsonb),
    'points', listings * 10 + invites * 50 + (case when phone_ok then 20 else 0 end) + reviews * 5 + follows * 10,
    'claimed', coalesce((select jsonb_agg(reward) from public.reward_claims where user_id = p_user), '[]'::jsonb))
  from c;
$$;
