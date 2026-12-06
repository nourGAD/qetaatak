-- 025: fix — 024's table-level "revoke update" also removed the column rights for editing your profile.
-- Users may edit only these columns of their own row (row rule "profiles update own").
-- phone stays writable only for older app versions: a trigger moves it to profile_private at once.
grant update (name, city, avatar_url, email_opt_out, daily_tips, store_name, store_bio, phone)
  on public.profiles to authenticated;

-- Older app versions save the phone with the profile: store it privately and set has_phone on the same
-- row here (the profile_private trigger must not update this row again while it is being updated).
create or replace function private.stash_phone()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.phone is not null then
    perform set_config('app.stashing_phone', '1', true);
    insert into public.profile_private (user_id, phone) values (new.id, nullif(trim(new.phone), ''))
    on conflict (user_id) do update set phone = excluded.phone;
    perform set_config('app.stashing_phone', '', true);
    new.has_phone := coalesce(trim(new.phone), '') <> '';
    new.phone := null;
  end if;
  return new;
end; $$;

create or replace function private.sync_has_phone()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if current_setting('app.stashing_phone', true) = '1' then
    return coalesce(new, old);
  end if;
  if tg_op = 'DELETE' then
    update public.profiles set has_phone = false where id = old.user_id;
    return old;
  end if;
  update public.profiles set has_phone = coalesce(new.phone, '') <> '' where id = new.user_id;
  return new;
end; $$;
