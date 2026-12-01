-- 018: keep the "store offers" tab filled. Once a week the quick offer searches
-- (عروض، سوبر ماركت، مطاعم ...) are refreshed from Waffarha/Carrefour, outside the users' daily limit.
create or replace function private.warm_deals()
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
    body    := jsonb_build_object('kind', 'deals_warm'),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret),
    timeout_milliseconds := 150000
  );
end; $$;

do $$ begin
  perform cron.unschedule('warm-deals') where exists (select 1 from cron.job where jobname = 'warm-deals');
  perform cron.schedule('warm-deals', '0 4 * * 6', 'select private.warm_deals()');
end $$;

-- Fill it now.
select private.warm_deals();
