-- The first bricks price was a year read from a headline: clear it and read the prices again. Safe to rerun.
update public.material_prices set price = null, prev_price = null, source = null, price_date = null where key = 'bricks_red' and price between 2020 and 2035;
delete from public.external_search_cache where query = 'pull:materials_pull';
do $$
begin
  perform cron.unschedule('materials-first') where exists (select 1 from cron.job where jobname = 'materials-first');
  perform cron.schedule('materials-first', '*/10 * * * *',
    $c$select private.refresh_materials(); select cron.unschedule('materials-first');$c$);
end $$;
select json_build_object('bricks', (select price from public.material_prices where key = 'bricks_red'));
