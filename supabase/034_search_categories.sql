-- Extend industrial and education discovery without removing existing categories.
select private.add_category('طاقة شمسية', 'Solar Energy', 'Business & Industrial', 'tools', 10);
select private.add_category('أتمتة صناعية', 'Industrial Automation', 'Business & Industrial', 'factory', 11);
select private.add_category('معدات مطاعم', 'Restaurant Equipment', 'Business & Industrial', 'shop', 12);
select private.add_category('تعبئة وتغليف', 'Packaging', 'Business & Industrial', 'inventory', 13);
select private.add_category('معدات طباعة', 'Printing Equipment', 'Business & Industrial', 'tools', 14);
select private.add_category('معدات مخازن', 'Warehouse Equipment', 'Business & Industrial', 'inventory', 15);
select private.add_category('كاميرات مراقبة وشبكات', 'Security & Networking', 'Mobiles & Electronics', 'laptop', 15);
select private.add_category('روبوتات وإلكترونيات', 'Robotics & Electronics', 'Mobiles & Electronics', 'laptop', 16);
-- Admin-only aggregate, no personal queries or identifiers.
create or replace function public.admin_search_quality()
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'not_admin'; end if;
  return (select jsonb_build_object(
    'cached_searches', count(*),
    'empty_searches', count(*) filter (where results = 0),
    'avg_results', coalesce(round(avg(results), 1), 0)
  ) from public.external_search_cache where fetched_at >= now() - interval '7 days');
end $$;
revoke all on function public.admin_search_quality() from public, anon;
grant execute on function public.admin_search_quality() to authenticated;
