-- Only report aggregate results of the cached API probe. No payloads in logs.
with probe as (
 select status_code,content::jsonb->'products' as products from net._http_response
 where created>now()-interval '20 minutes' and status_code=200 and content like '{"products":[%'
 order by id desc limit 1
)
select status_code,jsonb_array_length(products) as results,
 (select count(distinct item->>'product_url') from jsonb_array_elements(products) item
 where item->>'provider'='auto-deals:offers_sheet' and item->>'currency'='EGP' and item->>'product_url' like 'https://jmia.io/%') as egypt_affiliate_links
from probe;
