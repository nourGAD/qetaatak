-- 025: fix — 024's table-level "revoke update" also removed the column rights for editing your profile.
-- Users may edit only these columns of their own row (row rule "profiles update own").
-- phone stays writable only for older app versions: a trigger moves it to profile_private at once.
grant update (name, city, avatar_url, email_opt_out, daily_tips, store_name, store_bio, phone)
  on public.profiles to authenticated;
