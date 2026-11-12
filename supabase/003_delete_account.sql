-- =====================================================================
-- قطعتك — migration 003: users can delete their own account (Google Play requirement)
-- Run once in Supabase → SQL Editor.
-- Deleting the auth user cascades to profile, listings, images rows,
-- favorites, conversations, messages, saved searches and reports.
-- =====================================================================

create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not authenticated';
  end if;
  delete from auth.users where id = uid;
end; $$;

revoke execute on function public.delete_my_account() from public, anon;
grant  execute on function public.delete_my_account() to authenticated;
