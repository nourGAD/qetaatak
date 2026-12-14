-- 060: security fixes.
-- 1) profiles: a column-level REVOKE does nothing while the table-level SELECT grant exists,
--    so phone / email_opt_out / is_admin stayed readable. Switch to column-level grants
--    that leave those three out. The app reads its own through my_account() and admin
--    checks run inside the database (private.assert_admin), so nothing in the app changes.
do $$
declare cols text;
begin
  select string_agg(quote_ident(column_name), ', ' order by ordinal_position) into cols
    from information_schema.columns
   where table_schema = 'public' and table_name = 'profiles'
     and column_name not in ('phone', 'email_opt_out', 'is_admin');
  execute 'revoke select on public.profiles from anon, authenticated';
  execute format('grant select (%s) on public.profiles to anon, authenticated', cols);
end $$;

-- 2) bump_listing: refuse anyone who isn't the owner (a logged-out call used to slip
--    through because "seller_id <> null" is null, not true), and only logged-in users may call it.
create or replace function public.bump_listing(p_listing_id bigint)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare
  l public.listings;
  store boolean;
  wait interval;
begin
  if auth.uid() is null then
    raise exception 'permission denied' using errcode = '42501';
  end if;
  select * into l from public.listings where id = p_listing_id;
  if l.id is null or l.seller_id is distinct from auth.uid() then
    raise exception 'not_yours' using errcode = '42501';
  end if;
  if l.status not in ('active', 'reserved') then raise exception 'not_active'; end if;
  select is_store and coalesce(store_until, now()) >= now() into store from public.profiles where id = auth.uid();
  wait := case when coalesce(store, false) then interval '1 day' else interval '7 days' end;
  if l.bumped_at > now() - wait then
    raise exception 'bump_wait:%', to_char(l.bumped_at + wait, 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
  end if;
  update public.listings set bumped_at = now() where id = p_listing_id;
  return now() + wait;
end; $$;
revoke all on function public.bump_listing(bigint) from public, anon;
grant execute on function public.bump_listing(bigint) to authenticated;

-- 3) Per-minute rate limit for the search edge function (per IP).
create table if not exists private.rate_hits (
  key    text not null,
  bucket timestamptz not null,
  n      int not null default 1,
  primary key (key, bucket)
);
create or replace function public.take_rate(p_key text, p_limit int, p_seconds int)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  b timestamptz := to_timestamp(floor(extract(epoch from now()) / p_seconds) * p_seconds);
  c int;
begin
  insert into private.rate_hits as r (key, bucket, n) values (left(p_key, 120), b, 1)
    on conflict (key, bucket) do update set n = r.n + 1
    returning r.n into c;
  if random() < 0.02 then delete from private.rate_hits where bucket < now() - interval '1 hour'; end if;
  return c <= p_limit;
end; $$;
revoke all on function public.take_rate(text, int, int) from public, anon, authenticated;
grant execute on function public.take_rate(text, int, int) to service_role;

select has_column_privilege('anon', 'public.profiles', 'is_admin', 'select') as anon_reads_is_admin,
       has_column_privilege('authenticated', 'public.profiles', 'phone', 'select') as users_read_phone,
       has_column_privilege('anon', 'public.profiles', 'name', 'select') as anon_reads_name,
       has_function_privilege('anon', 'public.bump_listing(bigint)', 'execute') as anon_can_bump;
