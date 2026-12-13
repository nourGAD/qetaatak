-- 055: store pages with their own address: qetaatak.com/store/<slug>.
alter table public.profiles add column if not exists store_slug text;
create unique index if not exists profiles_store_slug_idx on public.profiles (store_slug) where store_slug is not null;
grant select (store_slug) on public.profiles to anon, authenticated;

-- A store owner (or an admin for anyone) picks the address: 3–30 small English letters, digits or dashes.
create or replace function public.set_store_slug(p_slug text, p_user uuid default null)
returns text language plpgsql security definer set search_path = public as $$
declare who uuid := coalesce(p_user, auth.uid()); s text := lower(trim(coalesce(p_slug, '')));
begin
  if auth.uid() is null then raise exception 'login'; end if;
  if who <> auth.uid() then perform private.assert_admin(); end if;
  if s = '' then
    update public.profiles set store_slug = null where id = who;
    return null;
  end if;
  if s !~ '^[a-z0-9]([a-z0-9-]{1,28})[a-z0-9]$' or s in ('admin', 'store', 'qetaatak', 'api', 'blog', 'help', 'support') then
    raise exception 'bad_slug';
  end if;
  if exists (select 1 from public.profiles where store_slug = s and id <> who) then raise exception 'taken'; end if;
  update public.profiles set store_slug = s where id = who;
  return s;
end; $$;
revoke all on function public.set_store_slug(text, uuid) from public, anon;
grant execute on function public.set_store_slug(text, uuid) to authenticated;
