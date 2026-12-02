-- 021: force update. The app compares its build number (the GitHub build number, e.g. 105)
-- with min_build; when lower it shows a screen that only lets you update from Google Play.
create table if not exists public.app_config (
  key        text primary key,
  value      jsonb not null,
  updated_at timestamptz not null default now()
);
alter table public.app_config enable row level security;
drop policy if exists "app config readable" on public.app_config;
create policy "app config readable" on public.app_config for select using (true);
grant select on public.app_config to anon, authenticated;

insert into public.app_config (key, value) values ('update', '{"min_build": 0, "latest_build": 0}')
on conflict (key) do nothing;

-- min_build: below this the app is blocked until updated. latest_build: below this a "new version" hint shows.
create or replace function public.admin_set_update(p_min_build int, p_latest_build int)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  update public.app_config
     set value = jsonb_build_object('min_build', greatest(p_min_build, 0), 'latest_build', greatest(p_latest_build, p_min_build, 0)),
         updated_at = now()
   where key = 'update';
end; $$;
revoke execute on function public.admin_set_update(int, int) from public, anon;
grant execute on function public.admin_set_update(int, int) to authenticated;
