-- 140: security check follow-up — hide internal profile fields from other users and visitors.
-- Anyone could read every account's banned flag, invite code, language and reminder times. The app reads
-- its own values through my_account() / admin functions, so nothing in the app needs these. Safe to rerun.
revoke select (is_banned, daily_tips, invite_code, locale, last_reminded_at, last_tip_at)
  on public.profiles from anon, authenticated;

select json_build_object('still_readable', (
  select count(*) from information_schema.column_privileges
   where table_schema = 'public' and table_name = 'profiles' and grantee in ('anon', 'authenticated')
     and privilege_type = 'SELECT'
     and column_name in ('is_banned', 'daily_tips', 'invite_code', 'locale', 'last_reminded_at', 'last_tip_at')));
