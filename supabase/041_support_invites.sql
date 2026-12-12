-- 041: the admin talks to users as "قطعتك" (official chat), invite codes, fuller user list for admins.

-- ---------- Official chat: one thread per user with the app ----------
create table if not exists public.support_messages (
  id         bigserial primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  from_app   boolean not null,            -- true: sent by an admin as "قطعتك"
  sent_by    uuid references public.profiles(id) on delete set null,
  body       text not null check (char_length(body) between 1 and 3000),
  created_at timestamptz not null default now(),
  read_at    timestamptz
);
create index if not exists support_messages_user_idx on public.support_messages (user_id, created_at desc);
alter table public.support_messages enable row level security;
drop policy if exists "own support messages" on public.support_messages;
create policy "own support messages" on public.support_messages for select to authenticated using (user_id = auth.uid());
revoke insert, update, delete on public.support_messages from anon, authenticated;
grant select on public.support_messages to authenticated;

-- The user's side.
create or replace function public.support_send(p_body text)
returns void language plpgsql security definer set search_path = public as $$
declare b text := left(trim(coalesce(p_body, '')), 3000); mid bigint;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  if b = '' then raise exception 'empty'; end if;
  if (select count(*) from public.support_messages where user_id = auth.uid() and not from_app
       and created_at > now() - interval '1 hour') >= 30 then raise exception 'too_many'; end if;
  insert into public.support_messages (user_id, from_app, sent_by, body) values (auth.uid(), false, auth.uid(), b)
    returning id into mid;
  perform private.call_notify(jsonb_build_object('type', 'support_to_admin', 'message_id', mid));
end; $$;

create or replace function public.support_mark_read()
returns void language sql security definer set search_path = public as $$
  update public.support_messages set read_at = now() where user_id = auth.uid() and from_app and read_at is null;
$$;

create or replace function public.support_unread()
returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from public.support_messages where user_id = auth.uid() and from_app and read_at is null;
$$;

-- The admin's side.
create or replace function public.admin_support_send(p_user uuid, p_body text)
returns void language plpgsql security definer set search_path = public as $$
declare b text := left(trim(coalesce(p_body, '')), 3000); mid bigint;
begin
  perform private.assert_admin();
  if b = '' then raise exception 'empty'; end if;
  insert into public.support_messages (user_id, from_app, sent_by, body) values (p_user, true, auth.uid(), b)
    returning id into mid;
  perform private.call_notify(jsonb_build_object('type', 'support', 'message_id', mid));
end; $$;

create or replace function public.admin_support_thread(p_user uuid)
returns setof public.support_messages language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  update public.support_messages set read_at = now() where user_id = p_user and not from_app and read_at is null;
  return query select * from public.support_messages where user_id = p_user order by created_at;
end; $$;

create or replace function public.admin_support_inbox()
returns table (user_id uuid, name text, phone text, last_body text, last_from_app boolean, last_at timestamptz, unread int)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select s.user_id, p.name, pp.phone, s.body, s.from_app, s.created_at,
           (select count(*)::int from public.support_messages x where x.user_id = s.user_id and not x.from_app and x.read_at is null)
      from (select distinct on (m.user_id) m.* from public.support_messages m order by m.user_id, m.created_at desc) s
      join public.profiles p on p.id = s.user_id
      left join public.profile_private pp on pp.user_id = s.user_id
     order by s.created_at desc
     limit 200;
end; $$;

-- ---------- Invite codes ----------
alter table public.profiles add column if not exists invite_code text;
update public.profiles set invite_code = upper(substr(md5(id::text), 1, 6)) where invite_code is null;
create unique index if not exists profiles_invite_code_idx on public.profiles (invite_code);
create or replace function private.set_invite_code() returns trigger language plpgsql as $$
begin
  if new.invite_code is null then new.invite_code := upper(substr(md5(new.id::text), 1, 6)); end if;
  return new;
end; $$;
drop trigger if exists profiles_invite_code on public.profiles;
create trigger profiles_invite_code before insert on public.profiles for each row execute function private.set_invite_code();

alter table public.profile_private add column if not exists referred_by uuid references public.profiles(id) on delete set null;
alter table public.profile_private add column if not exists referred_at timestamptz;

-- A new account (up to 30 days old) enters the code of the friend who invited them, once.
create or replace function public.apply_invite_code(p_code text)
returns text language plpgsql security definer set search_path = public as $$
declare inviter public.profiles; created timestamptz;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  select * into inviter from public.profiles where invite_code = upper(trim(coalesce(p_code, '')));
  if inviter.id is null then raise exception 'bad_code'; end if;
  if inviter.id = auth.uid() then raise exception 'own_code'; end if;
  select u.created_at into created from auth.users u where u.id = auth.uid();
  if created < now() - interval '30 days' then raise exception 'too_late'; end if;
  insert into public.profile_private (user_id) values (auth.uid()) on conflict (user_id) do nothing;
  if exists (select 1 from public.profile_private where user_id = auth.uid() and referred_by is not null) then
    raise exception 'already';
  end if;
  update public.profile_private set referred_by = inviter.id, referred_at = now() where user_id = auth.uid();
  return inviter.name;
end; $$;

create or replace function public.my_invites()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'code', (select invite_code from public.profiles where id = auth.uid()),
    'count', (select count(*) from public.profile_private where referred_by = auth.uid()),
    'used', (select referred_by is not null from public.profile_private where user_id = auth.uid()),
    'can_use', (select created_at > now() - interval '30 days' from auth.users where id = auth.uid()));
$$;

-- ---------- Admin: everyone who signed up, with what we know ----------
drop function if exists public.admin_find_users(text);
create or replace function public.admin_find_users(p_query text)
returns table (id uuid, email text, name text, phone text, verified boolean, is_admin boolean,
               is_store boolean, is_banned boolean, created_at timestamptz, listings bigint, trusted boolean,
               city text, last_seen_at timestamptz, phone_verified boolean, invites bigint, invited_by text,
               invite_code text, platform text, locale text)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query
    select p.id, u.email::text, p.name, pp.phone, p.verified,
           exists (select 1 from public.admins a where a.user_id = p.id),
           p.is_store, p.is_banned, u.created_at,
           (select count(*) from public.listings l where l.seller_id = p.id), p.trusted,
           p.city, p.last_seen_at, coalesce(p.phone_verified, false),
           (select count(*) from public.profile_private r where r.referred_by = p.id),
           (select x.name from public.profiles x where x.id = pp.referred_by),
           p.invite_code,
           (select d.platform from public.app_devices d where d.user_id = p.id order by d.last_seen desc limit 1),
           p.locale
      from public.profiles p
      join auth.users u on u.id = p.id
      left join public.profile_private pp on pp.user_id = p.id
     where coalesce(p_query, '') = ''
        or u.email ilike '%' || p_query || '%'
        or p.name ilike '%' || p_query || '%'
        or pp.phone ilike '%' || p_query || '%'
        or p.invite_code = upper(p_query)
     order by u.created_at desc
     limit 300;
end; $$;

do $$
declare f text;
begin
  foreach f in array array['support_send(text)', 'support_mark_read()', 'support_unread()', 'admin_support_send(uuid, text)',
                           'admin_support_thread(uuid)', 'admin_support_inbox()', 'apply_invite_code(text)', 'my_invites()',
                           'admin_find_users(text)']
  loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
