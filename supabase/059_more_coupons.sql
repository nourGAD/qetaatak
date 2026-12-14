-- More December 2026 Egypt coupons (bank-card and new-customer codes), checked 2026-12-14.
-- Never overwrites an existing entry or reactivates a disabled code. Safe to rerun.
-- Sources:
-- https://eg.pricena.com/en/offers/discountcodes (Amazon NBEDEC300 / NBEDEC500)
-- https://www.arabscoupon.com/p/amazon-egypt-discount-coupons.html (Amazon WELCOME10)
-- https://www.bankygate.com/en/products/offers/49 (Talabat, NBE Mastercard, no code)
with offers(store, title, code, url, sort) as (
  values
  ('Amazon', E'خصم 20% بحد أقصى 300 ج.م. ببطاقات البنك الأهلي NBE بلاتينيوم الائتمانية\nUp to 20% (max EGP 300) with NBE Platinum credit cards', 'NBEDEC300', 'https://www.amazon.eg', 20),
  ('Amazon', E'خصم 20% بحد أقصى 500 ج.م. ببطاقات البنك الأهلي NBE سيجنتشر الائتمانية\nUp to 20% (max EGP 500) with NBE Signature credit cards', 'NBEDEC500', 'https://www.amazon.eg', 21),
  ('Amazon', E'لأول طلب للعملاء الجدد: خصم 10% بحد أقصى 150 ج.م.، حد أدنى 700 ج.م. على منتجات مختارة\nNew customers, first order: 10% up to EGP 150, min EGP 700, selected items', 'WELCOME10', 'https://www.amazon.eg', 22),
  ('Talabat', E'خصم 20% بحد أقصى 60 ج.م. عند الدفع ببطاقة ماستركارد من البنك الأهلي (ذهبية وأعلى) - بدون كود\n20% up to EGP 60 with NBE Mastercard (Gold and above), no code needed', '', 'https://www.talabat.com/egypt', 23)
)
insert into public.coupons(store,title,code,url,region,expires_at,active,sort)
select o.store,o.title,nullif(o.code,''),o.url,'EG','2026-12-31 23:59:59+02'::timestamptz,true,o.sort
from offers o
where now() < '2026-12-31 23:59:59+02'::timestamptz
  and not exists (select 1 from public.coupons c
                  where lower(trim(c.store))=lower(trim(o.store))
                    and upper(coalesce(trim(c.code),''))=upper(o.code)
                    and (o.code<>'' or c.title=o.title))
on conflict do nothing;

select count(*) as active_egypt_coupons from public.coupons where active and region='EG' and expires_at>now();
