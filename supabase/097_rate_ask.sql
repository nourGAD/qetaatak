-- One friendly ask for a Google Play rating (no reward: Play forbids paid reviews). Once per user. Safe to rerun.
do $$
declare u record;
begin
  for u in select p.id, p.name from public.profiles p
            where p.last_seen_at > now() - interval '14 days' and p.created_at < now() - interval '2 days'
              and not exists (select 1 from public.support_messages m where m.user_id = p.id and m.kind = 'rate_ask')
  loop
    perform private.auto_message(u.id, 'rate_ask',
      'أهلاً يا ' || coalesce(nullif(private.first_name(u.name), ''), 'صديقنا') || ' 👋' || E'\n\n'
      || 'لو قطعتك عاجبك، ممكن تقيّمنا على جوجل بلاي؟ ⭐' || E'\n'
      || 'تقييمك بياخد دقيقة، وبيساعد ناس أكتر تلاقي التطبيق وبيخلّينا نكمّل نطوّر.' || E'\n'
      || 'https://play.google.com/store/apps/details?id=com.Qetaatak' || E'\n\n'
      || 'ولو فيه حاجة مضايقاك، قولّنا هنا الأول وهنصلّحها 🙏' || E'\n' || 'فريق قطعتك');
  end loop;
end $$;
select json_build_object('sent', (select count(*) from public.support_messages where kind = 'rate_ask'));
