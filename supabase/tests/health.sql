select json_build_object(
  'cron_failed_2d', (select coalesce(json_agg(x),'[]') from (select j.jobname, d.status, left(d.return_message,120) msg, d.start_time from cron.job_run_details d join cron.job j using (jobid) where d.start_time > now()-interval '2 days' and d.status <> 'succeeded' order by d.start_time desc limit 8) x),
  'cron_jobs', (select json_agg(jobname||' '||schedule) from cron.job),
  'daily', (select json_agg(x) from (select * from public.app_daily order by day desc limit 4) x),
  'listings', (select json_agg(x) from (select status, count(*) from public.listings group by status) x),
  'users', (select count(*) from public.profiles),
  'searches_today', (select count(*) from public.external_search_cache where fetched_at > date_trunc('day', now())),
  'products_by_cat_today', (select count(*) from public.external_products where updated_at > now()-interval '1 day'),
  'net_errors_2d', (select coalesce(json_agg(x),'[]') from (select status_code, left(coalesce(error_msg, content::text),120) m, created from net._http_response where created > now()-interval '2 days' and (status_code is null or status_code >= 400) order by created desc limit 6) x)
);
