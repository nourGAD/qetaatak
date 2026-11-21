-- Old store results that were category pages or had no photo: search them again.
delete from public.external_products where provider = 'serpapi' and source <> 'Amazon.eg'
  and (image_url is null or product_url ~ 'google\.[a-z.]+/(goto|url)');
delete from public.external_search_cache where query not like 'jobs:%';
select 'ok' as migration_010;
