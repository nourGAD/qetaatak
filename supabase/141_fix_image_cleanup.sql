-- 141: FIX — editing an ad re-saves its photos (new rows first, then the old rows are removed). The file
-- clean-up (131) queued the old rows' files even though the new rows point to the SAME files, so the hourly
-- cleaner removed photos that were still in use. Now:
--  * the queue never takes a file that anything still points to, and only files queued 30+ minutes ago;
--  * queued files still in use are dropped from the queue right now;
--  * photo rows whose file is already gone are removed (the ad shows its section picture instead of a
--    broken image) and each seller gets one apology message asking to add the photos again.
-- Safe to rerun.

create or replace function private.media_in_use(p_bucket text, p_path text)
returns boolean language sql stable security definer set search_path = public, private as $$
  select case p_bucket
    when 'listing-images' then exists (select 1 from public.listing_images where url like '%/listing-images/' || p_path)
                            or exists (select 1 from public.profiles where avatar_url like '%/listing-images/' || p_path)
    when 'listing-videos' then exists (select 1 from public.listings where video_url like '%/listing-videos/' || p_path)
    when 'chat-media' then exists (select 1 from public.messages m where p_path in (m.image_url, m.audio_url, m.video_url))
                        or exists (select 1 from public.support_messages m where p_path in (m.image_url, m.audio_url))
    else true end;
$$;

create or replace function public.media_trash_take(p_limit int default 500)
returns table (id bigint, bucket text, path text) language plpgsql security definer set search_path = public, private as $$
begin
  delete from private.media_trash t where private.media_in_use(t.bucket, t.path);
  return query
    select t.id, t.bucket, t.path from private.media_trash t
     where t.added_at < now() - interval '30 minutes'
     order by t.id limit greatest(1, least(p_limit, 1000));
end $$;
revoke all on function public.media_trash_take(int) from public, anon, authenticated;
grant execute on function public.media_trash_take(int) to service_role;

-- Stop the damage now.
delete from private.media_trash t where private.media_in_use(t.bucket, t.path);

-- Photos already lost: remove the broken rows and tell the sellers once.
do $$
declare r record;
begin
  create temp table broken on commit drop as
    select li.id, li.listing_id, l.seller_id, l.title
      from public.listing_images li join public.listings l on l.id = li.listing_id
     where li.url like '%/storage/v1/object/public/listing-images/%'
       and not exists (select 1 from storage.objects o
                        where o.bucket_id = 'listing-images'
                          and o.name = split_part(split_part(li.url, '/storage/v1/object/public/listing-images/', 2), '?', 1));
  delete from public.listing_images where id in (select id from broken);
  for r in select seller_id, string_agg(distinct title, '، ') as titles, count(distinct listing_id) as n
             from broken where seller_id is not null group by seller_id loop
    perform private.auto_message(r.seller_id, 'photos_lost',
      'بنعتذر جدًا 🙏 مشكلة فنية عندنا مسحت صور ' || r.n || ' من إعلاناتك (' || left(r.titles, 200) ||
      '). المشكلة اتصلحت — من فضلك افتح «إعلاناتي» وضيف الصور تاني. الإعلانات نفسها سليمة ومحدش شالها.');
  end loop;
  raise notice 'broken photos removed: %, ads: %, sellers: %',
    (select count(*) from broken), (select count(distinct listing_id) from broken), (select count(distinct seller_id) from broken);
end $$;

select json_build_object(
  'queued', (select count(*) from private.media_trash),
  'ads_without_photos', (select count(*) from public.listings l where l.status = 'active'
                           and not exists (select 1 from public.listing_images i where i.listing_id = l.id)));
