-- 085: read the offers sheet once now (new Noon rows); it keeps refreshing on its own schedule. Safe to rerun.
do $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_secret';
  if v_url is not null and v_secret is not null then
    perform net.http_post(url := v_url || '/functions/v1/global-search', body := jsonb_build_object('kind', 'sheet_auto'),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret),
      timeout_milliseconds := 60000);
  end if;
end $$;
