-- =====================================================================
-- قطعتك — migration 017: lessons, courses and study groups.
--   Teachers post lessons/courses, students post "need a teacher",
--   and anyone can start a study group that people join (seats).
-- Safe to run twice.
-- =====================================================================

select private.add_category('دروس خصوصية',        'Private Lessons',   'Education & Courses', 'school',  0);
select private.add_category('مجموعات دراسية',     'Study Groups',      'Education & Courses', 'groups',  1);
select private.add_category('مطلوب مدرس',         'Teacher Wanted',    'Education & Courses', 'person',  2);
select private.add_category('كورسات أونلاين',     'Online Courses',    'Education & Courses', 'laptop',  3);

create table if not exists public.group_members (
  listing_id bigint not null references public.listings(id) on delete cascade,
  user_id    uuid   not null references public.profiles(id) on delete cascade,
  joined_at  timestamptz not null default now(),
  primary key (listing_id, user_id)
);
alter table public.group_members enable row level security;
drop policy if exists "members read own or owner" on public.group_members;
create policy "members read own or owner" on public.group_members for select
  using (user_id = auth.uid()
         or exists (select 1 from public.listings l where l.id = listing_id and l.seller_id = auth.uid()));
grant select on public.group_members to authenticated;

-- How many joined (anyone can see the number).
create or replace function public.group_count(p_listing_id bigint)
returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from public.group_members where listing_id = p_listing_id;
$$;
grant execute on function public.group_count(bigint) to anon, authenticated;

-- Join a group if there is a free seat (seats come from listings.attrs.seats; no number = no limit).
create or replace function public.join_group(p_listing_id bigint)
returns int language plpgsql security definer set search_path = public as $$
declare
  l public.listings;
  seats int;
  n int;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  select * into l from public.listings where id = p_listing_id for update;
  if l.id is null or l.status not in ('active', 'reserved') then raise exception 'not_active'; end if;
  if l.seller_id = auth.uid() then raise exception 'own_group'; end if;
  seats := nullif(l.attrs->>'seats', '')::int;
  select count(*) into n from public.group_members where listing_id = p_listing_id;
  if seats is not null and n >= seats
     and not exists (select 1 from public.group_members where listing_id = p_listing_id and user_id = auth.uid()) then
    raise exception 'group_full';
  end if;
  insert into public.group_members (listing_id, user_id) values (p_listing_id, auth.uid()) on conflict do nothing;
  select count(*) into n from public.group_members where listing_id = p_listing_id;
  -- Group is full → mark it reserved so it shows as "complete".
  if seats is not null and n >= seats and l.status = 'active' then
    update public.listings set status = 'reserved' where id = p_listing_id;
  end if;
  return n;
end; $$;
grant execute on function public.join_group(bigint) to authenticated;

create or replace function public.leave_group(p_listing_id bigint)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  delete from public.group_members where listing_id = p_listing_id and user_id = auth.uid();
  select count(*) into n from public.group_members where listing_id = p_listing_id;
  return n;
end; $$;
grant execute on function public.leave_group(bigint) to authenticated;

-- Members list for the group owner (names only).
create or replace function public.group_members_of(p_listing_id bigint)
returns table (user_id uuid, name text, joined_at timestamptz)
language sql stable security definer set search_path = public as $$
  select m.user_id, p.name, m.joined_at
    from public.group_members m join public.profiles p on p.id = m.user_id
   where m.listing_id = p_listing_id
     and exists (select 1 from public.listings l where l.id = p_listing_id and l.seller_id = auth.uid())
   order by m.joined_at;
$$;
grant execute on function public.group_members_of(bigint) to authenticated;

select 'ok' as migration_017;
