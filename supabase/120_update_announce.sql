-- Tell everyone about the new version on Google Play (build 398), once. Safe to rerun:
-- the push is sent only if it wasn't sent before (app_config 'update_announced_398').

-- The app shows "update available" to anyone on an older build.
insert into public.app_config (key, value) values ('update', jsonb_build_object('latest_build', 398))
on conflict (key) do update
  set value = public.app_config.value || jsonb_build_object('latest_build',
        greatest(coalesce((public.app_config.value->>'latest_build')::int, 0), 398));

-- Send the push a few minutes from now (the notify function with the new kind deploys at the same time).
do $$
declare at timestamptz := now() + interval '5 minutes';
begin
  if exists (select 1 from public.app_config where key = 'update_announced_398') then return; end if;
  perform cron.unschedule('update-announce') where exists (select 1 from cron.job where jobname = 'update-announce');
  perform cron.schedule('update-announce', '* * * * *', format($c$
    select private.call_notify(jsonb_build_object(
      'type', 'update_announce', 'build', 398,
      'title_ar', '🚀 تحديث جديد لقطعتك!',
      'body_ar', 'مكالمات صوتية جوه الأبلكيشن، مجتمع قطعتك، مزادات، أسعار الحديد والعملات وحاجات كتير تانية. دوس وحدّث دلوقتي 👇',
      'title_en', '🚀 New Qetaatak update!',
      'body_en', 'In-app voice calls, the Qetaatak community, auctions, steel & currency prices and much more. Tap to update now 👇'))
    where now() > %L::timestamptz and not exists (select 1 from public.app_config where key = 'update_announced_398');
    insert into public.app_config (key, value) select 'update_announced_398', to_jsonb(now())
      where now() > %L::timestamptz on conflict (key) do nothing;
    select cron.unschedule('update-announce') where now() > %L::timestamptz;
  $c$, at, at, at));
end $$;

select json_build_object(
  'latest_build', (select value->>'latest_build' from public.app_config where key = 'update'),
  'scheduled', (select count(*) from cron.job where jobname = 'update-announce'));
