-- 142: read-only check after 141 — who got the photos apology, and where the photo-less ads come from.
select json_build_object(
  'apologies', (select count(*) from public.support_messages where kind = 'photos_lost'),
  'apology_sellers', (select json_agg(p.name) from public.support_messages m join public.profiles p on p.id = m.user_id where m.kind = 'photos_lost'),
  'no_photo_ads_by_seller', (select json_agg(x) from (
      select coalesce(p.store_name, p.name) as seller, count(*) as ads,
             min(l.created_at)::date as first, max(l.updated_at)::date as last_edit
        from public.listings l join public.profiles p on p.id = l.seller_id
       where l.status = 'active' and not exists (select 1 from public.listing_images i where i.listing_id = l.id)
       group by 1 order by 2 desc) x));
