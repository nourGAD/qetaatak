-- Fill exchange rates and the new Egyptian news feeds now (instead of waiting for someone to pull). Safe to rerun.
select private.refresh_news();
select json_build_object('fx_rows_before', (select count(*) from public.fx_rates),
                         'eg_news_before', (select count(*) from public.news_items where country = 'EG'));
