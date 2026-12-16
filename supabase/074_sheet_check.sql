-- Verify the import and request a cached-only sample of the shared app and web API.
select net.http_post(url := (select decrypted_secret from vault.decrypted_secrets where name='project_url')||'/functions/v1/global-search',body:='{"kind":"deals","country":"EG","q":"offers","live":false}'::jsonb,timeout_milliseconds:=20000);
select id,enabled,last_status,accepted,rejected,last_run,
 (select count(*) from public.external_products where provider='auto-deals:offers_sheet' and expires_at>now() and verified_until>now()) as visible,
 (select count(*) from public.external_products where provider='auto-deals:offers_sheet' and product_url like 'https://jmia.io/%' and expires_at>now() and verified_until>now()) as jumia_links,
 (select active from cron.job where jobname='offers-sheet') as scheduled
from public.auto_deal_sources where id='offers_sheet';
