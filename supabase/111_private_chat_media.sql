-- Chat photos and voice notes become private: the chat-media bucket is no longer public, messages keep the file
-- path, and the app shows files through short-lived signed links readable only by the people in that chat
-- (or the user and admins for Support). Safe to rerun.

update storage.buckets set public = false where id = 'chat-media';

-- Read: the two people in the chat, or the user / admins for Support.
drop policy if exists "chat media read" on storage.objects;
create policy "chat media read" on storage.objects for select to authenticated
  using (bucket_id = 'chat-media' and (
    ((storage.foldername(name))[1] = 'chat' and exists (select 1 from public.conversations c
        where c.id::text = (storage.foldername(name))[2] and auth.uid() in (c.buyer_id, c.seller_id)))
    or ((storage.foldername(name))[1] = 'support' and ((storage.foldername(name))[2] = auth.uid()::text or private.is_admin()))));

-- Old public links → paths (also for older app versions that still send full links).
create or replace function private.chat_media_path(v text)
returns text language sql immutable as $$
  select case when v like '%/storage/v1/object/public/chat-media/%'
              then regexp_replace(v, '^.*/storage/v1/object/public/chat-media/', '')
              when v like '%/storage/v1/object/sign/chat-media/%'
              then regexp_replace(regexp_replace(v, '^.*/storage/v1/object/sign/chat-media/', ''), '\?.*$', '')
              else v end;
$$;

create or replace function private.media_path_fix()
returns trigger language plpgsql as $$
begin
  new.image_url := private.chat_media_path(new.image_url);
  new.audio_url := private.chat_media_path(new.audio_url);
  return new;
end; $$;
-- Runs before media_guard ("aa_" sorts first).
drop trigger if exists aa_media_path on public.messages;
create trigger aa_media_path before insert on public.messages for each row execute function private.media_path_fix();
drop trigger if exists aa_media_path on public.support_messages;
create trigger aa_media_path before insert on public.support_messages for each row execute function private.media_path_fix();

update public.messages set image_url = private.chat_media_path(image_url) where image_url like '%/object/public/chat-media/%';
update public.messages set audio_url = private.chat_media_path(audio_url) where audio_url like '%/object/public/chat-media/%';
update public.support_messages set image_url = private.chat_media_path(image_url) where image_url like '%/object/public/chat-media/%';
update public.support_messages set audio_url = private.chat_media_path(audio_url) where audio_url like '%/object/public/chat-media/%';

-- Voice notes must be our own chat files.
create or replace function private.media_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare who uuid := coalesce(auth.uid(), new.sender_id);
begin
  if new.audio_url is not null then
    if new.audio_url !~ ('^chat/' || new.conversation_id || '/') then raise exception 'bad_media'; end if;
    if not private.is_admin() and private.voice_used(who) >= 2 then raise exception 'voice_limit'; end if;
    new.audio_ms := least(greatest(coalesce(new.audio_ms, 0), 0), 120000);
  end if;
  if new.image_url is not null and new.image_url !~ '^https://' and new.image_url !~ ('^chat/' || new.conversation_id || '/') then
    raise exception 'bad_media';
  end if;
  return new;
end $$;

create or replace function public.support_send(p_body text, p_image text default null, p_audio text default null, p_audio_ms int default null)
returns void language plpgsql security definer set search_path = public as $$
declare b text := left(trim(coalesce(p_body, '')), 3000); mid bigint;
  img text := private.chat_media_path(p_image); aud text := private.chat_media_path(p_audio);
begin
  if auth.uid() is null then raise exception 'login'; end if;
  if img is not null and img not like 'support/' || auth.uid()::text || '/%' then raise exception 'bad_media'; end if;
  if aud is not null then
    if aud not like 'support/' || auth.uid()::text || '/%' then raise exception 'bad_media'; end if;
    if private.voice_used(auth.uid()) >= 2 then raise exception 'voice_limit'; end if;
  end if;
  if b = '' then b := case when aud is not null then '🎤 رسالة صوتية' when img is not null then '📷 صورة' else '' end; end if;
  if b = '' then raise exception 'empty'; end if;
  if (select count(*) from public.support_messages where user_id = auth.uid() and not from_app
       and created_at > now() - interval '1 hour') >= 30 then raise exception 'too_many'; end if;
  insert into public.support_messages (user_id, from_app, sent_by, body, image_url, audio_url, audio_ms)
    values (auth.uid(), false, auth.uid(), b, img, aud, least(greatest(coalesce(p_audio_ms, 0), 0), 120000))
    returning id into mid;
  perform private.call_notify(jsonb_build_object('type', 'support_to_admin', 'message_id', mid));
end; $$;

create or replace function public.admin_support_send(p_user uuid, p_body text, p_image text default null, p_audio text default null, p_audio_ms int default null)
returns void language plpgsql security definer set search_path = public as $$
declare b text := left(trim(coalesce(p_body, '')), 3000); mid bigint;
  img text := private.chat_media_path(p_image); aud text := private.chat_media_path(p_audio);
begin
  perform private.assert_admin();
  if coalesce(img, aud, '') <> '' and coalesce(img, aud) not like 'support/%' then raise exception 'bad_media'; end if;
  if b = '' then b := case when aud is not null then '🎤 رسالة صوتية' when img is not null then '📷 صورة' else '' end; end if;
  if b = '' then raise exception 'empty'; end if;
  insert into public.support_messages (user_id, from_app, sent_by, body, image_url, audio_url, audio_ms)
    values (p_user, true, auth.uid(), b, img, aud, p_audio_ms)
    returning id into mid;
  perform private.call_notify(jsonb_build_object('type', 'support', 'message_id', mid));
end; $$;

-- Report: older chat photos that were saved in the public listing-images bucket (still reachable by link).
select json_build_object(
  'bucket_public', (select public from storage.buckets where id = 'chat-media'),
  'chat_media_files', (select count(*) from storage.objects where bucket_id = 'chat-media'),
  'old_public_chat_photos', (select count(*) from public.messages where image_url like '%/object/public/listing-images/chat/%'),
  'old_public_chat_photo_files', (select json_agg(name) from (select name from storage.objects
      where bucket_id = 'listing-images' and name like 'chat/%' order by created_at limit 50) x));
