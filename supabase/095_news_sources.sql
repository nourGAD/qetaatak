-- News: the same story may appear for several countries/topics, and publishers' feeds are shared ("ALL"). Safe to rerun.
alter table public.news_items drop constraint if exists news_items_url_key;
create unique index if not exists news_items_country_topic_url on public.news_items (country, topic, url);
select private.refresh_news();
select json_build_object('ok', true);
