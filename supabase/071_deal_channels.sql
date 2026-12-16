-- 071: following the deals channels (WhatsApp + Telegram) also earns follow points. Safe to rerun.
alter table public.social_follows drop constraint if exists social_follows_platform_check;
alter table public.social_follows add constraint social_follows_platform_check
  check (platform in ('facebook', 'instagram', 'tiktok', 'youtube', 'whatsapp', 'telegram'));

create or replace function public.claim_follow(p_platform text)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'login'; end if;
  if p_platform not in ('facebook', 'instagram', 'tiktok', 'youtube', 'whatsapp', 'telegram') then raise exception 'bad_platform'; end if;
  insert into public.social_follows (user_id, platform) values (auth.uid(), p_platform) on conflict do nothing;
  return found;
end; $$;
revoke all on function public.claim_follow(text) from public, anon;
grant execute on function public.claim_follow(text) to authenticated;
