-- 136: admins appear to everyone as the official Qetaatak account — name «قطعتك», the app logo, the verified
-- badge and a store that never ends — instead of their own names. Their own details are kept to switch back.
-- Also: nobody else can call themselves «قطعتك» / Qetaatak (no impersonation). Safe to rerun.

create table if not exists private.official_backup (
  user_id    uuid primary key references public.profiles(id) on delete cascade,
  name       text,
  avatar_url text,
  store_name text,
  store_bio  text,
  saved_at   timestamptz not null default now()
);

insert into private.official_backup (user_id, name, avatar_url, store_name, store_bio)
select p.id, p.name, p.avatar_url, p.store_name, p.store_bio
  from public.profiles p join public.admins a on a.user_id = p.id
on conflict (user_id) do nothing;

update public.profiles p
   set name = 'قطعتك',
       store_name = 'قطعتك | Qetaatak',
       store_bio = coalesce(nullif(p.store_bio, ''), 'الحساب الرسمي لتطبيق قطعتك — عروض، كوبونات، ودعم.'),
       avatar_url = 'https://qetaatak.com/icons/Icon-512.png',
       verified = true,
       is_store = true,
       store_until = null
  from public.admins a
 where a.user_id = p.id;

-- The first admin gets the store address /store/qetaatak (if free).
update public.profiles set store_slug = 'qetaatak'
 where id = (select user_id from public.admins order by created_at limit 1)
   and not exists (select 1 from public.profiles where store_slug = 'qetaatak');

-- Only admins may use the app's name.
create or replace function private.official_name_guard() returns trigger
language plpgsql as $$
begin
  if private.is_admin() or auth.uid() is null then return new; end if;
  if coalesce(new.name, '') ~* '(قطعتك|قطعتـك|qetaatak|qatatak)'
     or coalesce(new.store_name, '') ~* '(قطعتك|قطعتـك|qetaatak|qatatak)' then
    raise exception 'reserved_name';
  end if;
  return new;
end $$;
drop trigger if exists official_name_guard on public.profiles;
create trigger official_name_guard before insert or update of name, store_name on public.profiles
  for each row execute function private.official_name_guard();

select json_build_object(
  'official', (select count(*) from public.profiles p join public.admins a on a.user_id = p.id where p.name = 'قطعتك'),
  'ios_devices', (select count(*) from public.device_tokens where platform = 'ios'),
  'android_devices', (select count(*) from public.device_tokens where platform = 'android'),
  'voip', (select count(*) from public.voip_tokens));
