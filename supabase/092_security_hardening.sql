-- Security review fixes. Safe to rerun.

-- 1) Price history is written only by the server.
revoke insert, update, delete on public.external_price_history from anon, authenticated;

-- 2) Debug helper that listed request headers: nobody needs it.
revoke all on function public.request_header_names() from public, anon, authenticated;

-- 3) Logged-in-only actions: not callable by guests (they already check auth.uid(); this is a second lock).
do $$
declare f text;
begin
  foreach f in array array['public.join_group(bigint)', 'public.leave_group(bigint)', 'public.mark_read(bigint)', 'public.submit_score(text, integer, boolean)']
  loop
    begin
      execute format('revoke all on function %s from public, anon', f);
      execute format('grant execute on function %s to authenticated', f);
    exception when undefined_function then raise notice 'skip %', f;
    end;
  end loop;
end $$;

-- 4) Policies still checking the old profiles.is_admin column (no one has it any more; admins live in public.admins).
do $$
declare p record; q text; c text; n int := 0;
  pat constant text := 'COALESCE\(\(\s*SELECT\s+profiles\.is_admin\s+FROM\s+(public\.)?profiles\s+WHERE\s+\(profiles\.id\s*=\s*auth\.uid\(\)\)\s*\),\s*false\)';
begin
  for p in select schemaname, tablename, policyname, qual, with_check from pg_policies
            where coalesce(qual, '') ~* 'profiles\.is_admin' or coalesce(with_check, '') ~* 'profiles\.is_admin'
  loop
    q := regexp_replace(coalesce(p.qual, ''), pat, 'private.is_admin()', 'gi');
    c := regexp_replace(coalesce(p.with_check, ''), pat, 'private.is_admin()', 'gi');
    if q ~* 'profiles\.is_admin' or c ~* 'profiles\.is_admin' then
      raise notice 'not rewritten: %.% %', p.schemaname, p.tablename, p.policyname;
      continue;
    end if;
    if p.qual is not null then
      execute format('alter policy %I on %I.%I using (%s)', p.policyname, p.schemaname, p.tablename, q);
    end if;
    if p.with_check is not null then
      execute format('alter policy %I on %I.%I with check (%s)', p.policyname, p.schemaname, p.tablename, c);
    end if;
    n := n + 1;
  end loop;
  raise notice 'policies fixed: %', n;
end $$;

select json_build_object(
  'old_admin_policies_left', (select json_agg(schemaname || '.' || tablename || ': ' || policyname) from pg_policies
      where coalesce(qual, '') ~* 'profiles\.is_admin' or coalesce(with_check, '') ~* 'profiles\.is_admin'),
  'old_admin_functions', (select json_agg(n.nspname || '.' || p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname in ('public', 'private') and p.prosrc ~* 'is_admin\s+from\s+public\.profiles'),
  'anon_write_tables', (select json_agg(distinct table_name) from information_schema.role_table_grants
      where grantee = 'anon' and table_schema = 'public' and privilege_type in ('INSERT', 'UPDATE', 'DELETE')));
