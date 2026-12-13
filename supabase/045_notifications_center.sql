-- 045: notifications center (the bell tab). Every push the server sends to a user is also kept here,
-- so people who missed the push (or use the website) still see it. Plus new notifications:
-- a friend joined with your invite, someone saved your ad, and admin announcements (e.g. a new section).
create table if not exists public.notifications (
  id         bigserial primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  title      text not null,
  body       text not null default '',
  data       jsonb not null default '{}'::jsonb,
  group_key  text,                -- same group + still unread: update instead of adding (e.g. one chat)
  created_at timestamptz not null default now(),
  read_at    timestamptz
);
create index if not exists notifications_user_idx on public.notifications (user_id, created_at desc);
create index if not exists notifications_group_idx on public.notifications (user_id, group_key) where read_at is null;
alter table public.notifications enable row level security;
drop policy if exists "own notifications" on public.notifications;
create policy "own notifications" on public.notifications for select to authenticated using (user_id = auth.uid());
revoke insert, update, delete on public.notifications from anon, authenticated;
grant select on public.notifications to authenticated;

-- Server side (edge function, service role): keep one notification.
create or replace function public.notify_store(p_user uuid, p_title text, p_body text, p_data jsonb, p_group text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_user is null then return; end if;
  if p_group is not null then
    update public.notifications
       set title = left(p_title, 140), body = left(coalesce(p_body, ''), 500), data = coalesce(p_data, '{}'), created_at = now()
     where user_id = p_user and group_key = p_group and read_at is null;
    if found then return; end if;
  end if;
  insert into public.notifications (user_id, title, body, data, group_key)
    values (p_user, left(p_title, 140), left(coalesce(p_body, ''), 500), coalesce(p_data, '{}'), p_group);
  -- Keep the last 200 per person.
  delete from public.notifications where user_id = p_user and id < (
    select id from public.notifications where user_id = p_user order by id desc offset 199 limit 1);
end; $$;
revoke all on function public.notify_store(uuid, text, text, jsonb, text) from public, anon, authenticated;
grant execute on function public.notify_store(uuid, text, text, jsonb, text) to service_role;

create or replace function public.notifications_unread()
returns int language sql stable security definer set search_path = public as $$
  select count(*)::int from public.notifications where user_id = auth.uid() and read_at is null;
$$;
create or replace function public.notifications_mark_read(p_id bigint default null)
returns void language sql security definer set search_path = public as $$
  update public.notifications set read_at = now()
   where user_id = auth.uid() and read_at is null and (p_id is null or id = p_id);
$$;

-- A friend joined with your invite: tell the inviter.
create or replace function public.apply_invite_code(p_code text)
returns text language plpgsql security definer set search_path = public as $$
declare inviter public.profiles; created timestamptz; me text;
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
  select name into me from public.profiles where id = auth.uid();
  perform private.call_notify(jsonb_build_object('type', 'invite_joined', 'user_id', inviter.id, 'name', coalesce(me, '')));
  return inviter.name;
end; $$;

-- Someone saved your ad (at most once a day per ad).
create or replace function private.on_favorite_added()
returns trigger language plpgsql security definer set search_path = public as $$
declare l public.listings;
begin
  select * into l from public.listings where id = new.listing_id;
  if l.id is null or l.seller_id = new.user_id then return new; end if;
  if exists (select 1 from public.notifications n where n.user_id = l.seller_id and n.group_key = 'fav:' || l.id
               and n.created_at > now() - interval '1 day') then return new; end if;
  perform private.call_notify(jsonb_build_object('type', 'favorite_added', 'listing_id', l.id));
  return new;
exception when others then return new;
end; $$;
drop trigger if exists favorites_notify on public.favorites;
create trigger favorites_notify after insert on public.favorites for each row execute function private.on_favorite_added();

-- Admin announcement to everyone (optionally opens a section). Saved for every account, pushed to every phone.
create or replace function public.admin_announce(p_title text, p_body text, p_category_id int default null)
returns int language plpgsql security definer set search_path = public as $$
declare d jsonb; n int;
begin
  perform private.assert_admin();
  if coalesce(trim(p_body), '') = '' then raise exception 'empty'; end if;
  d := case when p_category_id is null then jsonb_build_object('type', 'home')
            else jsonb_build_object('type', 'open', 'screen', 'category:' || p_category_id) end;
  insert into public.notifications (user_id, title, body, data)
    select p.id, left(coalesce(nullif(trim(p_title), ''), 'قطعتك'), 140), left(p_body, 500), d
      from public.profiles p where not p.is_banned;
  get diagnostics n = row_count;
  perform private.call_notify(jsonb_build_object('type', 'broadcast', 'title', left(p_title, 80), 'body', left(p_body, 300),
                                                 'data', d, 'stored', true));
  return n;
end; $$;

do $$
declare f text;
begin
  foreach f in array array['notifications_unread()', 'notifications_mark_read(bigint)', 'apply_invite_code(text)',
                           'admin_announce(text, text, int)']
  loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- Welcome messages: also put a notification in the bell.
create or replace function private.send_welcome(p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
declare p public.profiles; m text; t timestamptz := now();
begin
  select * into p from public.profiles where id = p_user;
  if p.id is null then return; end if;
  if exists (select 1 from public.support_messages where user_id = p_user and kind = 'welcome') then return; end if;
  foreach m in array private.welcome_messages(p.name, p.invite_code) loop
    insert into public.support_messages (user_id, from_app, sent_by, body, created_at, kind) values (p_user, true, null, m, t, 'welcome');
    t := t + interval '1 second';
  end loop;
  insert into public.notifications (user_id, title, body, data, group_key)
    values (p_user, 'أهلاً بيك في قطعتك 👋', 'بعتنالك رسايل فيها كل الأقسام والمزايا وعرض المتجر المجاني 🎁',
            '{"type":"support"}', 'support');
end; $$;
