-- 083: no cap on how many live ads an account can have (the old limit was 20 for non-stores). Safe to rerun.
drop trigger if exists listing_limit on public.listings;
select count(*) as listing_limit_triggers from pg_trigger where tgname = 'listing_limit';
