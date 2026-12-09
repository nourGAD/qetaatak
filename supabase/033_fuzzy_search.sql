-- 033: typo-tolerant search. When the normal search finds nothing ("تلاجه شارب" typed "تلاجة شاب"),
-- the app asks for ads whose words are close (pg_trgm word similarity on the normalized text).
create extension if not exists pg_trgm;

create or replace function public.fuzzy_listing_ids(p_q text, p_limit int default 200)
returns setof bigint
language sql stable security definer set search_path = public, extensions as $$
  select l.id
    from public.listings l
   where l.status in ('active', 'reserved')
     and length(trim(coalesce(p_q, ''))) >= 3
     and public.ar_norm(p_q) <% l.search_text
   order by word_similarity(public.ar_norm(p_q), l.search_text) desc, l.bumped_at desc
   limit least(greatest(coalesce(p_limit, 200), 1), 500);
$$;
revoke all on function public.fuzzy_listing_ids(text, int) from public;
grant execute on function public.fuzzy_listing_ids(text, int) to anon, authenticated;
