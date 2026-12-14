-- 063: run the merchant feeds + Admitad coupon sync once now (it also runs every 6 hours).
-- The answer is kept in net._http_response (see db-check "coupon_sync"). Safe to rerun.
do $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_secret';
  if v_url is not null and v_secret is not null then
    perform net.http_post(
      url := v_url || '/functions/v1/global-search',
      body := jsonb_build_object('kind', 'deals_auto'),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret),
      timeout_milliseconds := 150000);
  end if;
end $$;
-- rerun 2026-12-14T1458
-- rerun 2026-12-14T1504
