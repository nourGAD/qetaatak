-- Store requests failed: the app sends phone + answers but only (user_id, store_name, months) were insertable. Safe to rerun.
grant insert (phone, answers) on public.store_requests to authenticated;
select json_build_object('ok', has_column_privilege('authenticated', 'public.store_requests', 'answers', 'INSERT'));
