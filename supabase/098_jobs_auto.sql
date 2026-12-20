-- Many more jobs: remote job APIs + popular job searches (Egypt, Saudi Arabia, UAE) refreshed every 6 hours. Safe to rerun.
create or replace function private.refresh_jobs(p_batch int default 8)
returns void language plpgsql security definer set search_path = public as $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_secret';
  if v_url is null or v_secret is null then return; end if;
  perform net.http_post(url := v_url || '/functions/v1/global-search', body := jsonb_build_object('kind', 'jobs_auto', 'batch', p_batch),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret),
    timeout_milliseconds := 150000);
end $$;
revoke all on function private.refresh_jobs(int) from public, anon, authenticated;

select cron.unschedule('jobs-refresh') where exists (select 1 from cron.job where jobname = 'jobs-refresh');
select cron.schedule('jobs-refresh', '15 */6 * * *', 'select private.refresh_jobs(8)');

select private.refresh_jobs(14);
select json_build_object('jobs_before', (select count(*) from public.external_jobs));
