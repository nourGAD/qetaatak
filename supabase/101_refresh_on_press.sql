-- Sections refresh only when someone pulls to refresh / taps refresh — no timers for content. Safe to rerun.
-- (Notifications, welcome messages, the daily Telegram post and clean-ups keep their schedules.)
do $$
declare j text;
begin
  foreach j in array array['auto-deals', 'offers-sheet', 'news-refresh', 'warm-deals', 'warm-jobs', 'jobs-refresh-a', 'jobs-refresh-b', 'jobs-refresh']
  loop
    perform cron.unschedule(j) where exists (select 1 from cron.job where jobname = j);
  end loop;
end $$;
select json_build_object('crons_left', (select json_agg(jobname order by jobname) from cron.job));
