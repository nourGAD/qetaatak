-- 027: jobs refresh once a week (Saturday 07:30 Cairo) instead of daily, to save searches.
-- Between refreshes people tap "refresh from the sites" in the app.
do $$ begin
  perform cron.unschedule('warm-jobs') where exists (select 1 from cron.job where jobname = 'warm-jobs');
  perform cron.schedule('warm-jobs', '30 5 * * 6', 'select private.warm_jobs()');
end $$;
-- Jobs stay 30 days, so a week between refreshes still leaves the list full.
