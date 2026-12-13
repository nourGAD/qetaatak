-- 053: tell everyone about the new website address (once per person), in their language, as a message from
-- "قطعتك" with a push.
do $$
declare r record;
begin
  for r in select p.id, p.name, p.locale from public.profiles p
            where not p.is_banned
              and not exists (select 1 from public.support_messages s where s.user_id = p.id and s.kind = 'launch_domain')
  loop
    perform private.auto_message(r.id, 'launch_domain', case when r.locale = 'en' then
      '🎉 Big news! Qetaatak now has its own website: qetaatak.com' || E'\n' ||
      'It goes live within a few hours. Open it from any phone or computer to browse every ad and post yours.' || E'\n' ||
      'Share it with your friends — your invite link moves to the new address too 🎁'
    else
      '🎉 خبر حلو يا ' || private.first_name(r.name) || '! قطعتك بقى ليه موقع جديد باسمه: qetaatak.com' || E'\n' ||
      'هيبقى شغال خلال ساعات قليلة، وتقدر تفتحه من أي موبايل أو كمبيوتر وتشوف كل الإعلانات وتنزّل إعلانك.' || E'\n' ||
      'شاركه مع أصحابك، ولينك الدعوة بتاعك هيبقى عليه كمان 🎁' end);
  end loop;
end $$;
