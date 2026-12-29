-- 129: a short video (up to 15 s) on ads for cars, real estate and mobile phones. Safe to rerun.
alter table public.listings add column if not exists video_url text;
grant insert (video_url) on public.listings to authenticated;
grant update (video_url) on public.listings to authenticated;

-- Clips (30 MB) under <user id>/.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('listing-videos', 'listing-videos', true, 31457280,
        array['video/mp4', 'video/quicktime', 'video/webm', 'video/3gpp'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists "listing video upload" on storage.objects;
create policy "listing video upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'listing-videos' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "listing video delete" on storage.objects;
create policy "listing video delete" on storage.objects for delete to authenticated
  using (bucket_id = 'listing-videos' and (storage.foldername(name))[1] = auth.uid()::text);

-- Only our own storage links, in the seller's folder.
create or replace function private.listing_video_guard() returns trigger
language plpgsql as $$
begin
  if new.video_url is not null and new.video_url !~ ('/storage/v1/object/public/listing-videos/' || new.seller_id::text || '/') then
    raise exception 'bad_video';
  end if;
  return new;
end $$;
drop trigger if exists listing_video_guard on public.listings;
create trigger listing_video_guard before insert or update of video_url on public.listings
  for each row execute function private.listing_video_guard();

select json_build_object('video_col', (select count(*) from information_schema.columns where table_name = 'listings' and column_name = 'video_url'),
                         'bucket', (select count(*) from storage.buckets where id = 'listing-videos'));
