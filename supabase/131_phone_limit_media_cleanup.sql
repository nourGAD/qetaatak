-- 131: (1) seller numbers back to 5 a day (2 for accounts younger than a day) — admin can still raise it per person.
--      (2) the sender can delete his chat message (photo / video / voice) for both sides.
--      (3) files of deleted messages, ads and accounts are really removed from storage: deletes queue the file
--          paths, and the notify function empties the queue every hour through the Storage API.
--      (4) chats last a month: anything older than 30 days is deleted daily; either side can delete a whole chat.
-- Safe to run twice.

-- ---------- (1) seller numbers ----------
create or replace function public.seller_phone(p_user uuid, p_listing int default null)
returns text language plpgsql security definer set search_path = public as $$
declare n int; lim int; young boolean;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  if p_user = auth.uid() then return (select phone from public.profile_private where user_id = p_user); end if;
  if p_listing is not null and exists (select 1 from public.listings where id = p_listing and seller_id = p_user and hide_phone) then
    return null;
  end if;
  if coalesce((select is_banned from public.profiles where id = auth.uid()), false) then raise exception 'banned'; end if;
  if not exists (select 1 from public.phone_reveals where viewer = auth.uid() and target = p_user and day = current_date) then
    select count(*) into n from public.phone_reveals where viewer = auth.uid() and day = current_date;
    young := coalesce((select created_at > now() - interval '1 day' from auth.users where id = auth.uid()), true);
    lim := private.user_limit(auth.uid(), 'phone', case when young then 2 else 5 end);
    if n >= lim and not private.is_admin() then raise exception 'phone_limit'; end if;
    insert into public.phone_reveals (viewer, target) values (auth.uid(), p_user) on conflict do nothing;
  end if;
  return (select phone from public.profile_private where user_id = p_user);
end; $$;

-- The defaults shown in my_limits / the admin view.
do $$
declare src text;
begin
  for src in select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
              where s.nspname = 'public' and p.proname in ('my_limits', 'admin_user_overview') loop
    src := replace(src, '''phone'', 40', '''phone'', 5');
    src := replace(src, 'user_limit(auth.uid(), ''phone'', 40)', 'user_limit(auth.uid(), ''phone'', 5)');
    execute src;
  end loop;
end $$;

-- ---------- (3) queue of files to remove ----------
create table if not exists private.media_trash (
  id       bigserial primary key,
  bucket   text not null,
  path     text not null,
  added_at timestamptz not null default now(),
  unique (bucket, path)
);

-- A public storage link or a bare path → (bucket, path) in the queue.
create or replace function private.trash_media(p_bucket text, p_value text)
returns void language plpgsql security definer set search_path = public, private as $$
declare v text := nullif(trim(coalesce(p_value, '')), '');
begin
  if v is null then return; end if;
  if v like 'http%' then
    if position('/storage/v1/object/public/' || p_bucket || '/' in v) = 0 then return; end if;
    v := split_part(v, '/storage/v1/object/public/' || p_bucket || '/', 2);
    v := split_part(v, '?', 1);
  end if;
  if v <> '' then
    insert into private.media_trash (bucket, path) values (p_bucket, v) on conflict do nothing;
  end if;
end $$;

create or replace function private.trash_message_media() returns trigger
language plpgsql security definer set search_path = public, private as $$
begin
  perform private.trash_media('chat-media', old.image_url);
  perform private.trash_media('chat-media', old.audio_url);
  perform private.trash_media('chat-media', old.video_url);
  return old;
end $$;
drop trigger if exists trash_message_media on public.messages;
create trigger trash_message_media after delete on public.messages
  for each row execute function private.trash_message_media();

create or replace function private.trash_support_media() returns trigger
language plpgsql security definer set search_path = public, private as $$
begin
  perform private.trash_media('chat-media', old.image_url);
  perform private.trash_media('chat-media', old.audio_url);
  return old;
end $$;
drop trigger if exists trash_support_media on public.support_messages;
create trigger trash_support_media after delete on public.support_messages
  for each row execute function private.trash_support_media();

create or replace function private.trash_listing_image() returns trigger
language plpgsql security definer set search_path = public, private as $$
begin
  perform private.trash_media('listing-images', old.url);
  return old;
end $$;
drop trigger if exists trash_listing_image on public.listing_images;
create trigger trash_listing_image after delete on public.listing_images
  for each row execute function private.trash_listing_image();

create or replace function private.trash_listing_video() returns trigger
language plpgsql security definer set search_path = public, private as $$
begin
  if tg_op = 'DELETE' then
    perform private.trash_media('listing-videos', old.video_url);
  elsif old.video_url is distinct from new.video_url then
    perform private.trash_media('listing-videos', old.video_url);
  end if;
  return null;
end $$;
drop trigger if exists trash_listing_video on public.listings;
create trigger trash_listing_video after delete or update of video_url on public.listings
  for each row execute function private.trash_listing_video();

-- ---------- (2) delete my message ----------
create or replace function public.delete_message(p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from public.messages where id = p_id and sender_id = auth.uid();
  if not found then raise exception 'not_allowed'; end if;
end $$;
revoke all on function public.delete_message(bigint) from public, anon;
grant execute on function public.delete_message(bigint) to authenticated;

-- The cleaner (notify function, service role) takes a batch and confirms what it removed.
create or replace function public.media_trash_take(p_limit int default 500)
returns table (id bigint, bucket text, path text) language sql security definer set search_path = public, private as $$
  select t.id, t.bucket, t.path from private.media_trash t order by t.id limit greatest(1, least(p_limit, 1000));
$$;
create or replace function public.media_trash_done(p_ids bigint[])
returns void language sql security definer set search_path = public, private as $$
  delete from private.media_trash where id = any(p_ids);
$$;
revoke all on function public.media_trash_take(int) from public, anon, authenticated;
revoke all on function public.media_trash_done(bigint[]) from public, anon, authenticated;
grant execute on function public.media_trash_take(int) to service_role;
grant execute on function public.media_trash_done(bigint[]) to service_role;

-- Old leftovers: chat files no message points to any more (e.g. from accounts deleted before this).
insert into private.media_trash (bucket, path)
select 'chat-media', o.name
  from storage.objects o
 where o.bucket_id = 'chat-media'
   and o.created_at < now() - interval '1 day'
   and not exists (select 1 from public.messages m where o.name in (m.image_url, m.audio_url, m.video_url))
   and not exists (select 1 from public.support_messages m where o.name in (m.image_url, m.audio_url))
on conflict do nothing;

-- Either side can delete the whole chat (for both); its files go too.
create or replace function public.delete_conversation(p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from public.conversations where id = p_id and auth.uid() in (buyer_id, seller_id);
  if not found then raise exception 'not_allowed'; end if;
end $$;
revoke all on function public.delete_conversation(bigint) from public, anon;
grant execute on function public.delete_conversation(bigint) to authenticated;

-- Everything in chats lasts a month: messages (text, photos, videos, voice) older than 30 days are deleted,
-- then chats left empty. Support-chat files older than 30 days are removed too (their text stays for support).
create or replace function private.expire_chats()
returns jsonb language plpgsql security definer set search_path = public, private as $$
declare m int; c int; s int;
begin
  delete from public.messages where created_at < now() - interval '30 days';
  get diagnostics m = row_count;
  delete from public.conversations cv
   where cv.last_message_at < now() - interval '30 days'
     and not exists (select 1 from public.messages x where x.conversation_id = cv.id);
  get diagnostics c = row_count;
  with old as (
    select id, image_url, audio_url from public.support_messages
     where created_at < now() - interval '30 days' and (image_url is not null or audio_url is not null)
  ), q as (
    select private.trash_media('chat-media', image_url), private.trash_media('chat-media', audio_url) from old
  )
  select count(*) into s from q;
  update public.support_messages set image_url = null, audio_url = null
   where created_at < now() - interval '30 days' and (image_url is not null or audio_url is not null);
  return jsonb_build_object('messages', m, 'chats', c, 'support_files', s);
end $$;

do $$ begin
  perform cron.unschedule('expire-chats') where exists (select 1 from cron.job where jobname = 'expire-chats');
  perform cron.schedule('expire-chats', '7 1 * * *', $c$ select private.expire_chats() $c$);  -- 03:07 Cairo daily
end $$;

-- ---------- hourly cleanup ----------
do $$ begin
  perform cron.unschedule('media-cleanup') where exists (select 1 from cron.job where jobname = 'media-cleanup');
  perform cron.schedule('media-cleanup', '23 * * * *', $c$ select private.call_notify('{"type": "media_cleanup"}'::jsonb) $c$);
end $$;

select json_build_object(
  'trash_table', (select count(*) from information_schema.tables where table_schema = 'private' and table_name = 'media_trash'),
  'cron', (select count(*) from cron.job where jobname = 'media-cleanup'),
  'expired', private.expire_chats(),
  'queued', (select count(*) from private.media_trash));
