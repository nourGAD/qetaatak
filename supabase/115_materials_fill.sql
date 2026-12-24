-- Fill building materials prices (the first tries found nothing). Safe to rerun.
create or replace function private.refresh_materials()
returns void language plpgsql security definer set search_path = public as $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_secret';
  if v_url is null or v_secret is null then return; end if;
  perform net.http_post(url := v_url || '/functions/v1/global-search', body := jsonb_build_object('kind', 'materials_auto'),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret),
    timeout_milliseconds := 120000);
end $$;
revoke all on function private.refresh_materials() from public, anon, authenticated;

-- Let the next pull in the app try again now.
delete from public.external_search_cache where query = 'pull:materials_pull';

-- Run once in ~10 minutes (after the new search code is deployed), then remove itself.
do $$
begin
  perform cron.unschedule('materials-first') where exists (select 1 from cron.job where jobname = 'materials-first');
  perform cron.schedule('materials-first', '*/10 * * * *',
    $c$select private.refresh_materials(); select cron.unschedule('materials-first');$c$);
end $$;

select json_build_object('scheduled', (select count(*) from cron.job where jobname = 'materials-first'));
