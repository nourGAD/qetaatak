-- Correct the five imported offers to the actual last valid calendar day in Egypt.
-- Separate the originally imported bilingual title lines without changing the campaign terms.
update public.coupons
set expires_at = '2026-12-31 23:59:59+02'::timestamptz,
    title = replace(title, ' | ', E'\n')
where region = 'EG' and expires_at = '2027-01-01 00:00:00+02'::timestamptz
  and title like '% | %'
  and (store,code) in (('Carrefour','MA15'),('Carrefour','MA20'),('Talabat','MASTERCARD'),('Coccaro Home','CIB10'),('Floward','QNBFIRST'));

select count(*) as active_egypt_official_coupons
from public.coupons
where active and region='EG' and expires_at>now()
  and (store,code) in (('Carrefour','MA15'),('Carrefour','MA20'),('Talabat','MASTERCARD'),('Coccaro Home','CIB10'),('Floward','QNBFIRST'));
