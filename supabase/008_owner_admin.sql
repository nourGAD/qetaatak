-- قطعتك — migration 008: the owner account is always an admin
-- (also when the account is created later). Safe to run twice.
create or replace function private.owner_admin()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from auth.users where id = new.id and lower(email) = 'nour0gad@gmail.com') then
    new.is_admin := true;
  end if;
  return new;
end; $$;

drop trigger if exists profiles_owner_admin on public.profiles;
create trigger profiles_owner_admin before insert on public.profiles
  for each row execute function private.owner_admin();

update public.profiles set is_admin = true
 where id in (select id from auth.users where lower(email) = 'nour0gad@gmail.com');

-- Shows which accounts are admins (printed in the workflow log).
select u.email, p.is_admin from public.profiles p join auth.users u on u.id = p.id where p.is_admin;
