-- Store link in reward messages; photos and voice notes (2 a day) in chats and in the chat with قطعتك. Safe to rerun.

create or replace function private.store_link(p_user uuid)
returns text language sql stable security definer set search_path = public as $$
  select case when store_slug is not null and store_slug <> '' then 'https://qetaatak.com/store/' || store_slug
              else 'https://qetaatak.com/s/' || id::text end
    from public.profiles where id = p_user;
$$;
revoke all on function private.store_link(uuid) from public, anon, authenticated;

create or replace function public.claim_reward(p_reward text)
returns void language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  pts jsonb := private.points_of(auth.uid());
  need int; label text; msg text; mid bigint; v_until timestamptz; v_listing bigint; v_name text;
begin
  if me is null then raise exception 'login'; end if;
  case p_reward
    when 'starter' then
      if (pts->>'invites')::int < 3 or (pts->>'listings')::int < 1 then raise exception 'not_yet'; end if;
      label := 'مهمة البداية: متجر موثّق شهر + شريك قطعتك';
    when 'bronze'  then need := 100;  label := 'برونزي: إعلان مميز 3 أيام';
    when 'silver'  then need := 300;  label := 'فضي: متجر شهر مجاناً';
    when 'gold'    then need := 700;  label := 'ذهبي: متجر 3 شهور مجاناً';
    when 'partner' then need := 1500; label := 'شريك قطعتك: متجر دايم مجاناً';
    else raise exception 'bad_reward';
  end case;
  if need is not null and (pts->>'points')::int < need then raise exception 'not_yet'; end if;
  insert into public.reward_claims (user_id, reward) values (me, p_reward) on conflict do nothing;
  if not found then raise exception 'already'; end if;

  select private.first_name(name) into v_name from public.profiles where id = me;

  if p_reward = 'bronze' then
    select id into v_listing from public.listings
     where seller_id = me and status = 'active' order by created_at desc limit 1;
    if v_listing is not null then
      update public.listings
         set featured_until = greatest(coalesce(featured_until, now()), now()) + interval '3 days'
       where id = v_listing;
      msg := 'آخر إعلان ليك بقى مميز ويظهر فوق لمدة 3 أيام ⭐';
    else
      msg := 'أول ما تنزّل إعلان، فريقنا هيخليه مميز 3 أيام ⭐';
    end if;
  else
    v_until := private.grant_store(me, case p_reward when 'gold' then 90 when 'partner' then null else 30 end);
    msg := 'متجرك الموثّق اتفعّل ✅' || case when v_until is null then ' — ودايم مجاناً'
             else ' لحد ' || to_char(v_until at time zone 'Africa/Cairo', 'DD/MM/YYYY') end
        || E'\n' || 'دلوقتي عندك علامة التوثيق وصفحة متجر باسمك، وإعلاناتك بتظهر بثقة أكبر.'
        || E'\n\n' || '🔗 لينك متجرك تبعته لأي حد:' || E'\n' || private.store_link(me)
        || E'\n' || 'وعشان يبقى اللينك باسمك: حسابي ← متجري ← "عنوان المتجر" واكتب اسم بالإنجليزي (مثلاً ahmed-store) ← حفظ.';
  end if;

  perform private.auto_message(me, 'reward_' || p_reward,
    'مبروك يا ' || v_name || ' 🎉' || E'\n\n' || 'مكافأة ' || label || ' اتفعّلت:' || E'\n' || msg
    || E'\n\n' || 'شكراً إنك معانا، وكمّل تجمع نقط للمكافأة اللي بعدها 🎁' || E'\n' || 'فريق قطعتك');

  insert into public.support_messages (user_id, from_app, sent_by, body)
    values (me, false, me, '🎁 مكافأة اتفعّلت تلقائي: ' || label || E'\n' || 'نقطي: ' || (pts->>'points'))
    returning id into mid;
  perform private.call_notify(jsonb_build_object('type', 'support_to_admin', 'message_id', mid));
end; $$;


revoke all on function public.claim_reward(text) from public, anon;
grant execute on function public.claim_reward(text) to authenticated;

-- ---------- Media columns ----------
alter table public.messages add column if not exists audio_url text;
alter table public.messages add column if not exists audio_ms int;
grant insert (audio_url, audio_ms) on public.messages to authenticated;
alter table public.support_messages add column if not exists image_url text;
alter table public.support_messages add column if not exists audio_url text;
alter table public.support_messages add column if not exists audio_ms int;

-- Voice notes and support photos live in their own public bucket.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chat-media', 'chat-media', true, 3145728,
        array['audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac', 'audio/webm', 'audio/ogg', 'audio/mpeg', 'audio/wav',
              'image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "chat media upload" on storage.objects;
create policy "chat media upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'chat-media' and (
    ((storage.foldername(name))[1] = 'chat' and exists (select 1 from public.conversations c
        where c.id::text = (storage.foldername(name))[2] and auth.uid() in (c.buyer_id, c.seller_id)))
    or ((storage.foldername(name))[1] = 'support' and (
        (storage.foldername(name))[2] = auth.uid()::text
        or private.is_admin()))));

-- ---------- 2 voice notes a day (Cairo day), admins exempt ----------
create or replace function private.voice_used(p_user uuid)
returns int language sql stable security definer set search_path = public as $$
  select ((select count(*) from public.messages where sender_id = p_user and audio_url is not null
            and created_at >= (date_trunc('day', now() at time zone 'Africa/Cairo') at time zone 'Africa/Cairo'))
        + (select count(*) from public.support_messages where user_id = p_user and not from_app and audio_url is not null
            and created_at >= (date_trunc('day', now() at time zone 'Africa/Cairo') at time zone 'Africa/Cairo')))::int;
$$;
revoke all on function private.voice_used(uuid) from public, anon, authenticated;

create or replace function public.voice_left()
returns int language sql stable security definer set search_path = public as $$
  select case when auth.uid() is null then 0
              when private.is_admin() then 99
              else greatest(0, 2 - private.voice_used(auth.uid())) end;
$$;
revoke all on function public.voice_left() from public, anon;
grant execute on function public.voice_left() to authenticated;

create or replace function private.media_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare who uuid := coalesce(auth.uid(), new.sender_id);
begin
  if new.audio_url is not null then
    if new.audio_url not like '%/storage/v1/object/public/chat-media/%' then raise exception 'bad_media'; end if;
    if not private.is_admin() and private.voice_used(who) >= 2 then raise exception 'voice_limit'; end if;
    new.audio_ms := least(greatest(coalesce(new.audio_ms, 0), 0), 120000);
  end if;
  return new;
end $$;
drop trigger if exists media_guard on public.messages;
create trigger media_guard before insert on public.messages for each row execute function private.media_guard();

-- ---------- Chat with قطعتك: photos and voice ----------
drop function if exists public.support_send(text);
create or replace function public.support_send(p_body text, p_image text default null, p_audio text default null, p_audio_ms int default null)
returns void language plpgsql security definer set search_path = public as $$
declare b text := left(trim(coalesce(p_body, '')), 3000); mid bigint;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  if p_image is not null and p_image not like '%/storage/v1/object/public/chat-media/support/' || auth.uid()::text || '/%' then raise exception 'bad_media'; end if;
  if p_audio is not null then
    if p_audio not like '%/storage/v1/object/public/chat-media/support/' || auth.uid()::text || '/%' then raise exception 'bad_media'; end if;
    if private.voice_used(auth.uid()) >= 2 then raise exception 'voice_limit'; end if;
  end if;
  if b = '' then b := case when p_audio is not null then '🎤 رسالة صوتية' when p_image is not null then '📷 صورة' else '' end; end if;
  if b = '' then raise exception 'empty'; end if;
  if (select count(*) from public.support_messages where user_id = auth.uid() and not from_app
       and created_at > now() - interval '1 hour') >= 30 then raise exception 'too_many'; end if;
  insert into public.support_messages (user_id, from_app, sent_by, body, image_url, audio_url, audio_ms)
    values (auth.uid(), false, auth.uid(), b, p_image, p_audio, least(greatest(coalesce(p_audio_ms, 0), 0), 120000))
    returning id into mid;
  perform private.call_notify(jsonb_build_object('type', 'support_to_admin', 'message_id', mid));
end; $$;
revoke all on function public.support_send(text, text, text, int) from public, anon;
grant execute on function public.support_send(text, text, text, int) to authenticated;

drop function if exists public.admin_support_send(uuid, text);
create or replace function public.admin_support_send(p_user uuid, p_body text, p_image text default null, p_audio text default null, p_audio_ms int default null)
returns void language plpgsql security definer set search_path = public as $$
declare b text := left(trim(coalesce(p_body, '')), 3000); mid bigint;
begin
  perform private.assert_admin();
  if coalesce(p_image, p_audio, '') <> '' and coalesce(p_image, p_audio) not like '%/storage/v1/object/public/chat-media/support/%' then raise exception 'bad_media'; end if;
  if b = '' then b := case when p_audio is not null then '🎤 رسالة صوتية' when p_image is not null then '📷 صورة' else '' end; end if;
  if b = '' then raise exception 'empty'; end if;
  insert into public.support_messages (user_id, from_app, sent_by, body, image_url, audio_url, audio_ms)
    values (p_user, true, auth.uid(), b, p_image, p_audio, p_audio_ms)
    returning id into mid;
  perform private.call_notify(jsonb_build_object('type', 'support', 'message_id', mid));
end; $$;
revoke all on function public.admin_support_send(uuid, text, text, text, int) from public, anon;
grant execute on function public.admin_support_send(uuid, text, text, text, int) to authenticated;

select json_build_object('bucket', (select public from storage.buckets where id = 'chat-media'),
  'link_test', private.store_link('6ed89eaa-30cf-4f08-88ad-4b4866d4bbac'));
