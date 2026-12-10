-- 037: "رقم متأكد" (verified number) through WhatsApp, free:
-- the app gives the user a code, the user sends it on WhatsApp to Qetaatak's number,
-- the wa-webhook function receives the message (it carries the sender's number) and confirms it.
-- Changing the phone removes the badge.

alter table public.profile_private add column if not exists phone_verified_at timestamptz;
alter table public.profiles add column if not exists phone_verified boolean not null default false;
grant select (phone_verified) on public.profiles to anon, authenticated;

-- New number → not verified any more.
create or replace function private.reset_phone_verified()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.phone is distinct from old.phone then
    new.phone_verified_at := null;
  end if;
  return new;
end; $$;
drop trigger if exists profile_private_reset_verified on public.profile_private;
create trigger profile_private_reset_verified before update on public.profile_private
  for each row execute function private.reset_phone_verified();

-- Keep profiles.has_phone / phone_verified in step with the private row.
create or replace function private.sync_has_phone()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if current_setting('app.stashing_phone', true) = '1' then
    return coalesce(new, old);
  end if;
  if tg_op = 'DELETE' then
    update public.profiles set has_phone = false, phone_verified = false where id = old.user_id;
    return old;
  end if;
  update public.profiles
     set has_phone = coalesce(new.phone, '') <> '',
         phone_verified = new.phone_verified_at is not null and coalesce(new.phone, '') <> ''
   where id = new.user_id;
  return new;
end; $$;

-- Old app versions save the phone on profiles (stashed into profile_private).
create or replace function private.stash_phone()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.phone is not null then
    perform set_config('app.stashing_phone', '1', true);
    insert into public.profile_private (user_id, phone) values (new.id, nullif(trim(new.phone), ''))
    on conflict (user_id) do update set phone = excluded.phone;
    perform set_config('app.stashing_phone', '', true);
    new.has_phone := coalesce(trim(new.phone), '') <> '';
    new.phone_verified := exists (select 1 from public.profile_private pp
                                   where pp.user_id = new.id and pp.phone_verified_at is not null);
    new.phone := null;
  end if;
  return new;
end; $$;

-- Codes waiting for their WhatsApp message.
create table if not exists public.phone_verifications (
  user_id    uuid primary key references public.profiles(id) on delete cascade,
  code       text not null,
  created_at timestamptz not null default now()
);
alter table public.phone_verifications enable row level security;
revoke all on public.phone_verifications from anon, authenticated;

-- Digits in international form: 01xxxxxxxxx → 201xxxxxxxxx, +20… / 0020… → 20…
create or replace function private.phone_digits(p text)
returns text language sql immutable as $$
  select case
    when d like '00%' then substr(d, 3)
    when d like '01%' and length(d) = 11 then '2' || d
    else d end
  from (select regexp_replace(coalesce(p, ''), '\D', '', 'g') as d) x;
$$;

-- The app asks for a code; the user then sends "تأكيد <code>" on WhatsApp.
create or replace function public.start_phone_verification()
returns text language plpgsql security definer set search_path = public as $$
declare
  v_code text;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  if not exists (select 1 from public.profile_private where user_id = auth.uid() and coalesce(phone, '') <> '') then
    raise exception 'phone_required';
  end if;
  v_code := lpad((floor(random() * 1000000))::int::text, 6, '0');
  insert into public.phone_verifications (user_id, code) values (auth.uid(), v_code)
  on conflict (user_id) do update set code = excluded.code, created_at = now();
  return v_code;
end; $$;
revoke all on function public.start_phone_verification() from public, anon;
grant execute on function public.start_phone_verification() to authenticated;

-- Called by the wa-webhook function (service role only) with the sender's number and the message text.
create or replace function public.confirm_phone_from_whatsapp(p_from text, p_text text)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_code text := substring(coalesce(p_text, '') from '(\d{6})');
  v_user uuid;
begin
  if v_code is null then return false; end if;
  select v.user_id into v_user
    from public.phone_verifications v
    join public.profile_private pp on pp.user_id = v.user_id
   where v.code = v_code
     and v.created_at > now() - interval '30 minutes'
     and private.phone_digits(pp.phone) = private.phone_digits(p_from)
   limit 1;
  if v_user is null then return false; end if;
  update public.profile_private set phone_verified_at = now() where user_id = v_user;
  delete from public.phone_verifications where user_id = v_user;
  return true;
end; $$;
revoke all on function public.confirm_phone_from_whatsapp(text, text) from public, anon, authenticated;
grant execute on function public.confirm_phone_from_whatsapp(text, text) to service_role;

-- Admin sets Qetaatak's WhatsApp number (the app shows the "verify" button only when it is set).
create or replace function public.admin_set_whatsapp(p_number text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  insert into public.app_config (key, value) values ('whatsapp', jsonb_build_object('number', private.phone_digits(p_number)))
  on conflict (key) do update set value = excluded.value, updated_at = now();
end; $$;
revoke all on function public.admin_set_whatsapp(text) from public, anon;
grant execute on function public.admin_set_whatsapp(text) to authenticated;
