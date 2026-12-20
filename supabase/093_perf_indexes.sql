-- Deals / lessons lookups use query LIKE 'deals:%' — a plain btree can't serve a prefix LIKE. Safe to rerun.
create index if not exists external_products_query_prefix_idx on public.external_products (query text_pattern_ops);
analyze public.external_products;
select json_build_object('ok', true);
