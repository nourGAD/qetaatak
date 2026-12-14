-- Official publicly announced Egyptian promotional codes, checked 2026-12-14.
-- Do not overwrite an administrator's existing entry or reactivate a disabled code.
-- Expiration dates are exclusive midnight Cairo time after the advertised final day.
-- Country is restricted to Egypt, and eligibility is shown directly on every coupon.
-- Sources:
-- https://www.cibeg.com/en/personal/cib-offers/offers (Carrefour, Talabat)
-- https://www.cibeg.com/en/personal/cib-offers/offers?oi=%7BC84B1804-7A19-4F45-BD4D-5F8A00A196BA%7D&pageno=1 (Coccaro)
-- https://www.qnb.com.eg/sites/qnb/qnbegypt/document/en/enfirstnewsletter#page=1 (Floward)
with offers(store, title, code, url, sort) as (
  values
  ('Carrefour', 'خصم لحد 150 ج.م. لحاملي CIB Mastercard Platinum، طلب شهري بحد أدنى 1000 ج.م. | Up to EGP 150, CIB Platinum, monthly order min EGP 1000', 'MA15', 'https://www.carrefouregypt.com/mafegy/en', 10),
  ('Carrefour', 'خصم لحد 20% (200 ج.م.) لحاملي CIB Mastercard World/World Elite، طلب شهري بحد أدنى 1000 ج.م. | Up to 20%, eligible cards, min EGP 1000', 'MA20', 'https://www.carrefouregypt.com/mafegy/en', 11),
  ('Talabat', 'خصم 20% على طلب توصيل شهري من التطبيق ببطاقة Mastercard مؤهلة من CIB، بدون Apple Pay أو Google Pay | Eligible CIB Mastercard, app only, 1 monthly order', 'MASTERCARD', 'https://www.talabat.com/egypt', 12),
  ('Coccaro Home', 'خصم 10% أونلاين ببطاقة CIB، غير الأجهزة المنزلية ولا يجمع مع عروض أخرى | 10% online with CIB card, excludes appliances & other promos', 'CIB10', 'https://coccarohome.com/', 13),
  ('Floward', 'خصم 10% لحد 1000 ج.م. لعملاء QNB First فقط | 10% off up to EGP 1000, QNB First customers only', 'QNBFIRST', 'https://floward.com/en-eg/cairo', 14)
)
insert into public.coupons(store,title,code,url,region,expires_at,active,sort)
select o.store,o.title,o.code,o.url,'EG','2027-01-01 00:00:00+02'::timestamptz,true,o.sort
from offers o
where now() < '2027-01-01 00:00:00+02'::timestamptz
  and not exists (select 1 from public.coupons c where lower(trim(c.store))=lower(trim(o.store)) and upper(trim(c.code))=upper(trim(o.code)))
on conflict do nothing;

-- Counts only, without exposing user data or credentials in the migration log.
select count(*) as active_egypt_official_coupons
from public.coupons
where active and region='EG' and expires_at>now()
  and (store,code) in (('Carrefour','MA15'),('Carrefour','MA20'),('Talabat','MASTERCARD'),('Coccaro Home','CIB10'),('Floward','QNBFIRST'));
