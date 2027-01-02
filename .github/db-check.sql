-- Read-only health checks (run by .github/workflows/db-check.yml). Only SELECTs here.
select json_build_object(
  'crons', (select json_agg(jobname || ' | ' || schedule || ' | ' || left(command, 90) order by jobname) from cron.job where active),
  'jobs', (select json_agg(json_build_object('via', via, 'n', n)) from (select via, count(*) n from public.external_jobs group by via order by 2 desc) x),
  'jobs_sample', (select json_agg(t) from (select title || ' | ' || coalesce(company,'') || ' | ' || coalesce(location,'') || ' | ' || query t from public.external_jobs where query not like 'feed:%' order by updated_at desc limit 8) x),
  'errors_7d', (select json_agg(json_build_object('n', n, 'v', v, 'p', p, 'm', m) order by n desc) from (
       select count(*) n, max(app_version) || ' ' || min(created_at)::date || '..' || max(created_at)::timestamp(0) || ' u' || count(distinct user_id) v, platform p, left(message, 150) m from public.app_errors
        where created_at > now() - interval '7 days' group by platform, left(message, 150) order by count(*) desc limit 15) e),
  'engage', json_build_object(
     'users', (select count(*) from public.profiles),
     'new_7d', (select count(*) from public.profiles where created_at > now() - interval '7 days'),
     'active_1d', (select count(*) from public.profiles where last_seen_at > now() - interval '1 day'),
     'active_7d', (select count(*) from public.profiles where last_seen_at > now() - interval '7 days'),
     'listings_live', (select count(*) from public.listings where status in ('active','reserved')),
     'listings_7d', (select count(*) from public.listings where created_at > now() - interval '7 days'),
     'sellers', (select count(distinct seller_id) from public.listings),
     'convs_7d', (select count(*) from public.conversations where created_at > now() - interval '7 days'),
     'msgs_7d', (select count(*) from public.messages where created_at > now() - interval '7 days'),
     'store_req', (select count(*) from public.store_requests),
     'stores', (select count(*) from public.profiles where is_store),
     'feature_req', (select count(*) from public.feature_requests),
     'searches_7d', (select coalesce(sum(n),0) from public.search_terms where day > current_date - 7),
     'top_search', (select json_agg(query) from (select query from public.search_terms where day > current_date - 7 group by query order by sum(n) desc limit 15) t),
     'cats', (select json_agg(c) from (select coalesce(c.name_ar,'?') || ':' || count(*) c from public.listings l left join public.categories c on c.id = l.category_id where l.status = 'active' group by c.name_ar order by count(*) desc limit 8) x)),
  'awin_coupons', (select json_agg(json_build_object('store', store, 'title', left(title, 60), 'code', code, 'region', region)) from public.coupons where source like 'awin%'),
  'net_last', (select json_agg(json_build_object('st', status_code, 'c', left(content::text, 2500), 'at', created) order by created desc) from (select * from net._http_response order by created desc limit 4) r),
  'news', (select json_agg(json_build_object('c', country, 't', topic, 'n', n)) from (select country, topic, count(*) n from public.news_items group by 1,2) x),
  'gold', (select json_agg(json_build_object('cur', currency, 'k21', k21, 'k24', k24, 'chg', change_pct, 'at', updated_at)) from public.gold_prices),
  'calls', (select json_agg(x) from (select c.status, c.created_at, c.answered_at, c.connected_at, (select count(*) from public.call_ice i where i.call_id = c.id and i.sender_id = c.caller_id) ice_caller, (select count(*) from public.call_ice i where i.call_id = c.id and i.sender_id = c.callee_id) ice_callee from public.calls c order by c.created_at desc limit 8) x),
  'materials', (select json_agg(json_build_object('k', key, 'p', price, 's', source, 'd', price_date)) from public.material_prices),
  'fx', (select json_agg(json_build_object('c', code, 'usd', per_usd, 'prev', prev_per_usd)) from public.fx_rates where code in ('EGP','EUR','SAR')),
  'news_sources', (select json_agg(country || '/' || topic || '/' || source || ': ' || n) from (select country, topic, source, count(*) n from public.news_items group by 1,2,3 order by 1,2,3) x),
  'perf', json_build_object(
    'seq_scans', (select json_agg(json_build_object('t', relname, 'seq', seq_scan, 'idx', idx_scan, 'rows', n_live_tup) order by seq_tup_read desc)
                  from (select * from pg_stat_user_tables where schemaname = 'public' order by seq_tup_read desc limit 10) x),
    'unused_idx', (select json_agg(indexrelname) from pg_stat_user_indexes where schemaname = 'public' and idx_scan = 0),
    'slow', (select json_agg(json_build_object('ms', round(mean_exec_time::numeric, 1), 'calls', calls, 'q', left(regexp_replace(query, '\s+', ' ', 'g'), 140)) order by total_exec_time desc)
             from (select * from extensions.pg_stat_statements where query not ilike '%pg_stat%' order by total_exec_time desc limit 12) s)),
  'sec', json_build_object(
    'no_rls', (select json_agg(c.relname) from pg_class c join pg_namespace n on n.oid = c.relnamespace
               where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity),
    'anon_tables', (select json_agg(distinct table_name) from information_schema.role_table_grants
               where grantee = 'anon' and table_schema = 'public' and privilege_type in ('INSERT','UPDATE','DELETE')),
    'anon_funcs', (select json_agg(p.proname order by p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
               where n.nspname = 'public' and has_function_privilege('anon', p.oid, 'EXECUTE')),
    'definer_no_path', (select json_agg(n.nspname || '.' || p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
               where n.nspname in ('public','private') and p.prosecdef
                 and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%')),
    'buckets', (select json_agg(json_build_object('id', id, 'public', public, 'max', file_size_limit, 'mime', allowed_mime_types)) from storage.buckets),
    'admins', (select count(*) from public.admins),
    'profile_admins', (select count(*) from public.profiles where is_admin)),
  'outreach', (select json_agg(json_build_object('email', email, 'status', status, 'sent', sent_at)) from public.partner_outreach),
  'zahra', (select json_agg(json_build_object('id', p.id, 'name', p.name, 'created', p.created_at, 'seen', p.last_seen_at,
      'is_store', p.is_store, 'store_until', p.store_until, 'verified', p.verified, 'pts', private.points_of(p.id),
      'claims', (select json_agg(json_build_object('r', c.reward, 'at', c.created_at)) from public.reward_claims c where c.user_id = p.id),
      'store_req', (select json_agg(json_build_object('at', r.created_at, 'status', r.status, 'trial', r.trial_given)) from public.store_requests r where r.user_id = p.id),
      'listings', (select json_agg(json_build_object('t', l.title, 'st', l.status, 'at', l.created_at)) from public.listings l where l.seller_id = p.id),
      'invitees', (select json_agg(json_build_object('name', q.name, 'created', q.created_at, 'seen', q.last_seen_at,
           'listings', (select count(*) from public.listings l2 where l2.seller_id = q.id)))
         from public.profile_private pp join public.profiles q on q.id = pp.user_id where pp.referred_by = p.id)))
    from public.profiles p where p.name ilike '%الزهر%'),
  'sizes', json_build_object('db_mb', pg_database_size(current_database())/1048576,
     'storage_mb', (select coalesce(sum((metadata->>'size')::bigint),0)/1048576 from storage.objects),
     'storage_files', (select count(*) from storage.objects)),
  'totals', json_build_object(
     'users', (select count(*) from public.profiles),
     'users_7d', (select count(*) from public.profiles where created_at > now() - interval '7 days'),
     'active_7d', (select count(*) from public.profiles where last_seen_at > now() - interval '7 days'),
     'devices', (select count(*) from public.device_tokens),
     'listings_live', (select count(*) from public.listings where status in ('active','reserved')),
     'listings_all', (select count(*) from public.listings),
     'stores', (select count(*) from public.profiles where is_store),
     'store_requests', (select count(*) from public.store_requests),
     'coupons_live', (select count(*) from public.coupons where active and (expires_at is null or expires_at > now())),
     'store_products', (select count(*) from public.external_products),
     'messages', (select count(*) from public.messages),
     'searches_30d', (select coalesce(sum(n),0) from public.search_terms where day > current_date - 30),
     'installs', (select count(*) from public.app_devices),
     'first_user', (select min(created_at)::date from public.profiles)),
  'sheet_source', (select row_to_json(a) from public.auto_deal_sources a where id = 'offers_sheet'),
  'sheet_rows', (select json_agg(x) from (select source, currency, count(*) n,
                  count(*) filter (where expires_at > now()) live, max(updated_at) last
                  from public.external_products where provider = 'auto-deals:offers_sheet'
                  group by 1, 2 order by 3 desc) x),
  'channel_post', (select json_build_object('day', day, 'chars', length(text_ar)) from public.channel_posts order by day desc limit 1),
  'channel_send', (select left(content::text, 300) from net._http_response
                    where created > now() - interval '20 hours' and content::text like '%"posted"%' order by id desc limit 1),
  'coupon_sync', (select left(content::text, 400) from net._http_response
                   where created > now() - interval '3 hours' and content::text like '%admitad%' order by id desc limit 1),
  'coupons_by_source', (select json_agg(x) from (select coalesce(source, 'manual') src, region, count(*) n
                         from public.coupons where active and (expires_at is null or expires_at > now()) group by 1, 2 order by 3 desc) x),
  'dec_update', json_build_object(
     'messages', (select count(*) from public.support_messages where kind = 'dec_update'),
     'users_with_phone_token', (select count(distinct s.user_id) from public.support_messages s
                                 join public.device_tokens d on d.user_id = s.user_id where s.kind = 'dec_update'),
     'emails_sent', (select count(*) from public.email_campaign_sends where campaign = 'dec_update_2026'),
     'notify_calls_1h', (select json_agg(x) from (select status_code, count(*) n from net._http_response
                          where created > now() - interval '1 hour' group by status_code) x),
     'email_call', (select left(content::text, 200) from net._http_response
                     where created > now() - interval '1 hour' and content::text like '%"skipped"%' order by id desc limit 1)),
  'profiles_table_grants', (select json_agg(x) from (select grantee, privilege_type from information_schema.role_table_grants
                           where table_schema = 'public' and table_name = 'profiles' and grantee in ('anon', 'authenticated')) x),
  'profiles_column_grants', (select json_agg(x) from (select grantee, string_agg(column_name, ',' order by column_name) cols
                            from information_schema.column_privileges where table_schema = 'public' and table_name = 'profiles'
                             and grantee in ('anon', 'authenticated') and privilege_type = 'SELECT' group by grantee) x),
  'profiles_policies', (select json_agg(x) from (select policyname, cmd, roles::text, qual from pg_policies
                       where schemaname = 'public' and tablename = 'profiles') x),
  'cron_jobs', (select json_agg(json_build_object('job', jobname, 'schedule', schedule, 'active', active)) from cron.job),
  'cron_last_runs', (select json_agg(x) from (select j.jobname, d.status, d.start_time, left(d.return_message, 120) msg
                       from cron.job_run_details d join cron.job j on j.jobid = d.jobid
                      order by d.start_time desc limit 15) x),
  'notify_calls_24h', (select json_agg(x) from (select status_code, count(*) n from net._http_response
                        where created > now() - interval '24 hours' group by status_code) x),
  'notify_last', (select json_agg(x) from (select id, status_code, left(content::text, 160) body, created
                    from net._http_response order by id desc limit 12) x),
  'notifications_24h', (select json_agg(x) from (select data->>'type' type, count(*) n, count(read_at) read
                         from public.notifications where created_at > now() - interval '24 hours' group by 1) x),
  'device_tokens', (select count(*) from public.device_tokens),
  'device_token_users', (select count(distinct user_id) from public.device_tokens),
  'support_last', (select json_agg(x) from (select id, from_app, kind, left(body, 40) body, created_at, read_at, pushed_at
                    from public.support_messages order by id desc limit 10) x),
  'welcome_by_locale', (select json_agg(x) from (select p.locale, count(distinct s.user_id) users
                         from public.support_messages s join public.profiles p on p.id = s.user_id
                        where s.kind = 'welcome' group by p.locale) x),
  'welcome_en_check', (select json_agg(x) from (select p.locale, left(s.body, 30) first_line, count(*) n
                         from public.support_messages s join public.profiles p on p.id = s.user_id
                        where s.kind = 'welcome' and s.body like any (array['أهلاً بيك%', 'Welcome to%']) group by 1, 2) x),
  'locales', (select json_agg(x) from (select locale, count(*) n from public.profiles group by locale) x),
  'users_total', (select count(*) from public.profiles where not is_banned),
  'users_with_email', (select count(*) from public.profiles p join auth.users u on u.id = p.id
                       where not p.is_banned and u.email is not null and u.email not like '%@phone.%' and not coalesce(p.email_opt_out, false)),
  'emails_24h', (select count(*) from net._http_response where created > now() - interval '24 hours' and content::text like '%messageId%'),
  'countries', (select json_agg(x) from (select country, count(*) n from public.app_devices group by country order by 2 desc limit 10) x),
  'ios_push', json_build_object(
     'tokens_by_platform', (select json_agg(x) from (select platform, count(*) n, max(updated_at)::timestamp(0) last from public.device_tokens group by platform) x),
     'ios_tokens', (select json_agg(x) from (select left(t.token, 12) tok, p.name, t.updated_at::timestamp(0) at from public.device_tokens t join public.profiles p on p.id = t.user_id where t.platform = 'ios' order by t.updated_at desc limit 10) x),
     'ios_installs', (select json_agg(x) from (select version, count(*) n, max(last_seen)::timestamp(0) last from public.app_devices where platform = 'ios' group by version order by 3 desc limit 6) x),
     'ios_users_no_token', (select count(distinct d.user_id) from public.app_devices d where d.platform = 'ios' and d.user_id is not null and d.last_seen > now() - interval '3 days'
                             and not exists (select 1 from public.device_tokens t where t.user_id = d.user_id and t.platform = 'ios')),
     'ios_errors', (select json_agg(x) from (select app_version v, created_at::timestamp(0) at, left(message, 160) m from public.app_errors where platform = 'ios' and created_at > now() - interval '5 days' order by created_at desc limit 10) x))
) as report;
