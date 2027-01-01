-- 144: a friendly note to the «المنار» store: its 78 ads have no photos. Sent once.
do $$
declare uid uuid;
begin
  for uid in select p.id from public.profiles p where p.store_name = 'المنار'
               and not exists (select 1 from public.support_messages m where m.user_id = p.id and m.kind = 'add_photos') loop
    perform private.auto_message(uid, 'add_photos',
      'أهلًا بيك في قطعتك 🌟 لاحظنا إن إعلانات متجرك لسه من غير صور. الإعلان بالصور بيتشاف ويتباع أسرع بكتير. ' ||
      'تقدر تضيف الصور من «إعلاناتي» ← افتح الإعلان ← تعديل، أو تحط روابط الصور في شيت الإكسيل (عمود «روابط الصور») وترفعه تاني. ' ||
      'ولو محتاج أي مساعدة احنا هنا 🙏');
  end loop;
end $$;
select json_build_object('sent', (select count(*) from public.support_messages where kind = 'add_photos'));
