-- Jobs refresh every 10 days instead of every 6 hours (all terms, in two halves an hour apart). Safe to rerun.
select cron.unschedule('jobs-refresh') where exists (select 1 from cron.job where jobname = 'jobs-refresh');
select cron.unschedule('jobs-refresh-a') where exists (select 1 from cron.job where jobname = 'jobs-refresh-a');
select cron.unschedule('jobs-refresh-b') where exists (select 1 from cron.job where jobname = 'jobs-refresh-b');
select cron.schedule('jobs-refresh-a', '15 3 1,11,21 * *', 'select private.refresh_jobs(22)');
select cron.schedule('jobs-refresh-b', '15 4 1,11,21 * *', 'select private.refresh_jobs(22)');
select json_build_object('jobs_crons', (select json_agg(jobname || ' ' || schedule) from cron.job where jobname like 'jobs-refresh%'));
