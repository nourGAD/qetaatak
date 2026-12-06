-- 023: has_phone as a plain column (a computed field needs the whole row, which visitors can't read).
drop function if exists public.has_phone(public.profiles);
alter table public.profiles add column if not exists has_phone boolean not null default false;
update public.profiles p set has_phone = exists (
  select 1 from public.profile_private pp where pp.user_id = p.id and coalesce(pp.phone, '') <> '');

create or replace function private.sync_has_phone()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    update public.profiles set has_phone = false where id = old.user_id;
    return old;
  end if;
  update public.profiles set has_phone = coalesce(new.phone, '') <> '' where id = new.user_id;
  return new;
end; $$;
drop trigger if exists profile_private_has_phone on public.profile_private;
create trigger profile_private_has_phone after insert or update or delete on public.profile_private
  for each row execute function private.sync_has_phone();

grant select (has_phone) on public.profiles to anon, authenticated;
