-- 046: the visitor's country from the request (Cloudflare adds cf-ipcountry in front of the API).
create or replace function public.request_country()
returns text language sql stable security definer set search_path = public as $$
  select upper(nullif(coalesce(
    current_setting('request.headers', true)::json->>'cf-ipcountry',
    current_setting('request.headers', true)::json->>'x-vercel-ip-country'), ''));
$$;
grant execute on function public.request_country() to anon, authenticated;

-- Which headers arrive (names only), to check what the API passes on.
create or replace function public.request_header_names()
returns text language sql stable security definer set search_path = public as $$
  select string_agg(k, ',' order by k) from json_object_keys(current_setting('request.headers', true)::json) k;
$$;
grant execute on function public.request_header_names() to anon, authenticated;
