-- 133: ad 127's whole title was a link to another store (cezma) — it's an ad for another site, so it is
-- taken down and the owner is told why. Safe to rerun.
do $$
declare r record;
begin
  for r in select id, seller_id from public.listings
            where id = 127 and status <> 'removed' and private.has_outside_link(title) loop
    update public.listings set status = 'removed' where id = r.id;
    perform private.auto_message(r.seller_id, 'ad_links_removed',
      'إعلانك اتشال لأن عنوانه كان لينك لمتجر على موقع تاني. ممنوع الإعلان عن مواقع أو تطبيقات تانية في قطعتك — تقدر تنزل منتجاتك نفسها بصورها وأسعارها، أو ترفعها كلها مرة واحدة من Excel من «إعلاناتي».');
  end loop;
end $$;

select json_build_object('still_with_links',
  (select count(*) from public.listings where status <> 'removed'
     and (private.has_outside_link(title) or private.has_outside_link(description))));
