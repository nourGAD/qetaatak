-- 082: when someone has 5 live ads, قطعتك sends them one friendly message (in the app, so they can reply)
-- and one email about building websites, software and apps for their business. Once per person. Safe to rerun.
create or replace function private.power_seller_check()
returns trigger language plpgsql security definer set search_path = public as $$
declare n int; loc text;
begin
  if new.status not in ('active', 'reserved') then return new; end if;
  select count(*) into n from public.listings where seller_id = new.seller_id and status in ('active', 'reserved');
  if n < 5 then return new; end if;
  -- reach_milestone sends the email (notify) only the first time.
  if private.reach_milestone(new.seller_id, 'power_seller') then
    select locale into loc from public.profiles where id = new.seller_id;
    perform private.auto_message(new.seller_id, 'power_seller', case when loc = 'en' then
      '🚀 You have 5 ads on Qetaatak — your business is growing!' || E'\n\n' ||
      'If your shop needs a website, software to run it (stock, orders, invoices) or a mobile app, the Qetaatak team builds them.' || E'\n' ||
      'Reply here with what you need — the first consultation is free.' || E'\n\n' ||
      'Our work: https://nourgad.github.io'
    else
      '🚀 عندك 5 إعلانات على قطعتك — شغلك بيكبر!' || E'\n\n' ||
      'لو محلك أو شغلك محتاج موقع، أو برنامج يرتّب الشغل (مخزون، طلبات، فواتير)، أو تطبيق موبايل — فريق قطعتك بيعمله.' || E'\n' ||
      'رد هنا وقولنا محتاج إيه، والاستشارة الأولى ببلاش.' || E'\n\n' ||
      'نماذج من شغلنا: https://nourgad.github.io' end);
  end if;
  return new;
end $$;
revoke all on function private.power_seller_check() from public, anon, authenticated;
drop trigger if exists power_seller_check on public.listings;
create trigger power_seller_check after insert or update of status on public.listings
for each row execute function private.power_seller_check();

select count(*) as sellers_with_5_live_ads from (
  select seller_id from public.listings where status in ('active', 'reserved') group by seller_id having count(*) >= 5) s;

-- Sellers who already have 5 live ads get it now (one listing each re-checks; the milestone keeps it to once).
update public.listings set status = status where id in (
  select max(id) from public.listings where status in ('active', 'reserved') group by seller_id having count(*) >= 5);
