-- Users can read their own recently viewed listings ("suggested for you" on the home page).
drop policy if exists "views read own" on public.listing_views;
create policy "views read own" on public.listing_views for select using (user_id = auth.uid());
grant select on public.listing_views to authenticated;
select 'ok' as migration_011;
