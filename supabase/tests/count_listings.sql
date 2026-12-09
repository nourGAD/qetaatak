select json_agg(x) from (select status, count(*) from public.listings group by status) x;
