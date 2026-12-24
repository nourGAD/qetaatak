-- Profiles are no longer a full member directory: a profile row is visible when the person shows up somewhere
-- in the app (has ads, is a store, wrote posts/comments/reviews), or is connected to me (chat, follow, block),
-- or it is me, or I am an admin. Inactive accounts can't be listed in bulk any more. Safe to rerun.
create or replace function private.profile_visible(p uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select p = auth.uid()
      or private.is_admin()
      or exists (select 1 from public.profiles x where x.id = p and x.is_store)
      or exists (select 1 from public.listings l where l.seller_id = p and l.status <> 'removed')
      or exists (select 1 from public.posts s where s.user_id = p and s.status = 'active')
      or exists (select 1 from public.post_comments k where k.user_id = p and k.status = 'active')
      or exists (select 1 from public.seller_reviews r where r.reviewer_id = p or r.seller_id = p)
      or (auth.uid() is not null and (
           exists (select 1 from public.conversations c where (c.buyer_id = p and c.seller_id = auth.uid()) or (c.seller_id = p and c.buyer_id = auth.uid()))
        or exists (select 1 from public.follows f where (f.follower_id = auth.uid() and f.seller_id = p) or (f.follower_id = p and f.seller_id = auth.uid()))
        or exists (select 1 from public.user_blocks b where b.blocker_id = auth.uid() and b.blocked_id = p)));
$$;
revoke all on function private.profile_visible(uuid) from public;
grant execute on function private.profile_visible(uuid) to anon, authenticated;

drop policy if exists "profiles readable" on public.profiles;
create policy "profiles readable" on public.profiles for select using (private.profile_visible(id));

create index if not exists listings_seller_status_idx on public.listings (seller_id, status);

select json_build_object(
  'all_profiles', (select count(*) from public.profiles),
  'visible_to_strangers', (select count(*) from public.profiles x where x.is_store
     or exists (select 1 from public.listings l where l.seller_id = x.id and l.status <> 'removed')
     or exists (select 1 from public.posts s where s.user_id = x.id and s.status = 'active')
     or exists (select 1 from public.post_comments k where k.user_id = x.id and k.status = 'active')
     or exists (select 1 from public.seller_reviews r where r.reviewer_id = x.id or r.seller_id = x.id)));
