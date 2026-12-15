-- 070: daily deals post (Telegram channel + text for WhatsApp), weekly deals email, and bank/installment offers.
-- Safe to rerun.

-- The daily post, kept so the admin can copy it to the WhatsApp channel.
create table if not exists public.channel_posts (
  day        date primary key,
  text_ar    text not null,
  created_at timestamptz not null default now()
);
alter table public.channel_posts enable row level security;
revoke all on public.channel_posts from anon, authenticated;
create or replace function public.admin_channel_posts()
returns table(day date, text_ar text) language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  return query select c.day, c.text_ar from public.channel_posts c order by c.day desc limit 14;
end $$;
revoke all on function public.admin_channel_posts() from public, anon;
grant execute on function public.admin_channel_posts() to authenticated;

-- notify calls that take longer than a few seconds (emails to everyone).
create or replace function private.call_notify_long(p jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_secret';
  if v_url is null or v_secret is null then return; end if;
  perform net.http_post(url := v_url || '/functions/v1/notify', body := p,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret),
    timeout_milliseconds := 150000);
end $$;

do $$ begin
  perform cron.unschedule('daily-channel-post') where exists (select 1 from cron.job where jobname = 'daily-channel-post');
  perform cron.unschedule('weekly-deals-email') where exists (select 1 from cron.job where jobname = 'weekly-deals-email');
  -- 17:00 Cairo every day; Friday 10:00 Cairo.
  perform cron.schedule('daily-channel-post', '0 15 * * *', $c$select private.call_notify_long('{"type":"daily_channel_post"}'::jsonb)$c$);
  perform cron.schedule('weekly-deals-email', '0 8 * * 5', $c$select private.call_notify_long('{"type":"weekly_deals_email"}'::jsonb)$c$);
end $$;

-- Bank and installment offers live with the coupons, marked kind = 'installment'.
alter table public.coupons add column if not exists kind text not null default 'coupon';
do $$ begin
  alter table public.coupons add constraint coupons_kind_check check (kind in ('coupon', 'installment'));
exception when duplicate_object then null; end $$;

-- Checked 2026-12-15:
-- CIB × noon: up to 36 months (admin fees apply), min EGP 500, until 31 Dec 2026 — egykwt.com (citing عالم المال)
-- FABMISR × Lazurde: 6 months 0% interest, until 31 Dec 2026 — bankygate.com/products/offers/120
-- Suez Canal Bank year-end festival: up to 18 months 0% interest/fees at selected brands, 1 Nov–31 Dec 2026 — eltaameer.com/archives/484247
with offers(store, title, url, sort) as (
  values
  ('noon', E'تقسيط حتى 36 شهر ببطاقات CIB الائتمانية على نون (بمصاريف إدارية)، حد أدنى 500 ج.م\nUp to 36 months with CIB credit cards on noon (admin fees apply), min EGP 500', 'https://www.noon.com/egypt-ar/', 40),
  ('لازوردي Lazurde', E'تقسيط 6 شهور بدون فوائد ببطاقات بنك أبوظبي الأول مصر (FABMISR) أونلاين وفي الفروع\n6 months 0% interest with FABMISR credit cards, online and in stores', 'https://www.lazurde.com/', 41),
  ('بنك قناة السويس', E'مهرجان نهاية العام: تقسيط حتى 18 شهر بدون فوائد أو مصاريف إدارية عند براندات مختارة ببطاقات بنك قناة السويس\nYear-end festival: up to 18 months, 0% interest and fees at selected brands with Suez Canal Bank cards', 'https://www.scbank.com.eg/', 42)
)
insert into public.coupons(store, title, code, url, region, expires_at, active, sort, kind)
select o.store, o.title, null, o.url, 'EG', '2026-12-31 23:59:59+02'::timestamptz, true, o.sort, 'installment'
from offers o
where not exists (select 1 from public.coupons c where c.store = o.store and c.title = o.title);

select (select count(*) from cron.job where jobname in ('daily-channel-post', 'weekly-deals-email')) as jobs,
       (select count(*) from public.coupons where kind = 'installment') as installment_offers;
