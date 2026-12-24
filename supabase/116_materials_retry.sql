-- Try filling building materials prices again (the AI model name changed), every 10 minutes until prices
-- arrive, for at most about an hour. Safe to rerun.
do $$
begin
  perform cron.unschedule('materials-first') where exists (select 1 from cron.job where jobname = 'materials-first');
  perform cron.schedule('materials-first', '*/10 * * * *', $c$
    select private.refresh_materials() where not exists (select 1 from public.material_prices where price is not null);
    select cron.unschedule('materials-first') where exists (select 1 from public.material_prices where price is not null)
      or now() > timestamptz '2026-12-24 05:30:00+00';
  $c$);
end $$;
delete from public.external_search_cache where query = 'pull:materials_pull';
select json_build_object('scheduled', (select count(*) from cron.job where jobname = 'materials-first'));
