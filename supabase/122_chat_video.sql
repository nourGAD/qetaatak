-- Videos in chat (up to ~1 minute / 50 MB), stored privately like chat photos and voice notes. Safe to rerun.
alter table public.messages add column if not exists video_url text;
grant insert (video_url) on public.messages to authenticated;

update storage.buckets
   set file_size_limit = 52428800,
       allowed_mime_types = array['audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac', 'audio/webm', 'audio/ogg', 'audio/mpeg', 'audio/wav',
                                  'image/jpeg', 'image/png', 'image/webp',
                                  'video/mp4', 'video/quicktime', 'video/webm', 'video/3gpp']
 where id = 'chat-media';

create or replace function private.media_path_fix()
returns trigger language plpgsql as $$
begin
  new.image_url := private.chat_media_path(new.image_url);
  new.audio_url := private.chat_media_path(new.audio_url);
  if tg_table_name = 'messages' then
    new.video_url := private.chat_media_path(new.video_url);
  end if;
  return new;
end; $$;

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
  if new.video_url is not null and new.video_url !~ ('^chat/' || new.conversation_id || '/') then
    raise exception 'bad_media';
  end if;
  return new;
end $$;

select json_build_object(
  'video_col', (select count(*) from information_schema.columns where table_name = 'messages' and column_name = 'video_url'),
  'limit', (select file_size_limit from storage.buckets where id = 'chat-media'));
