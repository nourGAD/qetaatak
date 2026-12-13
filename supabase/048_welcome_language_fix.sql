-- 048: English users who got the Arabic welcome (sent before 047) get it again in English;
-- a small admin lookup (language, country, invite code) so ready-made messages go in the user's language.
do $$
declare r record;
begin
  for r in select distinct s.user_id from public.support_messages s join public.profiles p on p.id = s.user_id
            where s.kind = 'welcome' and p.locale = 'en' and s.body like 'أهلاً بيك في قطعتك%'
  loop
    delete from public.support_messages where user_id = r.user_id and kind = 'welcome';
    delete from public.notifications where user_id = r.user_id and group_key = 'support' and read_at is null;
    perform private.send_welcome(r.user_id);
  end loop;
end $$;

create or replace function public.admin_user_brief(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return (select jsonb_build_object('locale', p.locale, 'country', p.country, 'invite_code', p.invite_code, 'name', p.name)
            from public.profiles p where p.id = p_user);
end; $$;
revoke all on function public.admin_user_brief(uuid) from public, anon;
grant execute on function public.admin_user_brief(uuid) to authenticated;
