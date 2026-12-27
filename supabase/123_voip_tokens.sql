-- iPhone call push tokens (Apple VoIP / PushKit), separate from the Android FCM tokens. Safe to rerun.
create table if not exists public.voip_tokens (
  token      text primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  updated_at timestamptz not null default now()
);
create index if not exists voip_tokens_user on public.voip_tokens (user_id);
alter table public.voip_tokens enable row level security;
revoke all on public.voip_tokens from anon, authenticated;
grant all on public.voip_tokens to service_role;

create or replace function public.register_voip(p_token text)
returns void language sql security definer set search_path = public as $$
  insert into public.voip_tokens (token, user_id, updated_at)
  select p_token, auth.uid(), now() where auth.uid() is not null and length(p_token) between 32 and 200
  on conflict (token) do update set user_id = auth.uid(), updated_at = now();
$$;
revoke all on function public.register_voip(text) from public, anon;
grant execute on function public.register_voip(text) to authenticated;

select json_build_object('ok', to_regclass('public.voip_tokens') is not null);
