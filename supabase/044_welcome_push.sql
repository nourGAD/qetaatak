-- 044: a push for the welcome messages. Right at sign-up the phone isn't registered for notifications yet,
-- so every 5 minutes we push to new users whose phone is now registered and who haven't opened the messages.
alter table public.support_messages add column if not exists pushed_at timestamptz;

create or replace function private.push_pending_welcome()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  for r in
    select s.user_id, min(s.id) as first_id
      from public.support_messages s
     where s.kind = 'welcome' and s.read_at is null and s.pushed_at is null
       and s.created_at between now() - interval '3 days' and now() - interval '2 minutes'
       and exists (select 1 from public.device_tokens d where d.user_id = s.user_id)
     group by s.user_id
     limit 200
  loop
    perform private.call_notify(jsonb_build_object('type', 'support', 'message_id', r.first_id));
    update public.support_messages set pushed_at = now() where user_id = r.user_id and kind = 'welcome';
    n := n + 1;
  end loop;
  return n;
end; $$;

do $$ begin
  perform cron.unschedule('welcome-push') where exists (select 1 from cron.job where jobname = 'welcome-push');
  perform cron.schedule('welcome-push', '*/5 * * * *', 'select private.push_pending_welcome()');
end $$;
