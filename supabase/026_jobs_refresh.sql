-- 026: fill the Jobs tab every day from Egypt's job sites (Wuzzuf, LinkedIn, Bayt, Forasna, Indeed, Tanqeeb).
create or replace function private.warm_jobs()
returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  v_url    text;
  v_secret text;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_secret';
  if v_url is null or v_secret is null then return; end if;
  perform net.http_post(
    url     := v_url || '/functions/v1/global-search',
    body    := jsonb_build_object('kind', 'jobs_warm'),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret),
    timeout_milliseconds := 150000
  );
end; $$;

do $$ begin
  perform cron.unschedule('warm-jobs') where exists (select 1 from cron.job where jobname = 'warm-jobs');
  perform cron.schedule('warm-jobs', '30 5 * * *', 'select private.warm_jobs()');
end $$;

-- Old job results (older than 30 days) go away.
do $$ begin
  perform cron.unschedule('jobs-cleanup') where exists (select 1 from cron.job where jobname = 'jobs-cleanup');
  perform cron.schedule('jobs-cleanup', '45 3 * * *', $c$ delete from public.external_jobs where updated_at < now() - interval '30 days' $c$);
end $$;
