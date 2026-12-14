-- Official codes/offers reviewed 2026-12-14.
-- CIB: https://www.cibeg.com/en/personal/segments/plus
-- QNB: https://qnbcapital.com/sites/qnb/qnbegypt/document/en/enSunriseHotel
-- Sunrise public offer: https://www.sunrise-resorts.com/offers-packages
-- Do not reactivate or overwrite coupons maintained by administrators.
with offers(store,title,code,url,expires_at,sort) as (
  values
    ('La Blanca', 'خصم 10% ببطاقة CIB Plus، لا يجمع مع خصومات أخرى | 10% with CIB Plus card, no stacking', 'CIBPLUS10', 'https://www.lablancaegypt.com/', '2027-01-01 00:00:00+02'::timestamptz, 15),
    ('Mystic', 'خصم 10% ببطاقة CIB Plus، لا يجمع مع خصومات أخرى | 10% with CIB Plus card, no stacking', 'CIBPLUS10', 'https://www.cibeg.com/en/personal/segments/plus', '2027-01-01 00:00:00+02'::timestamptz, 16),
    ('Cache', 'خصم 10% ببطاقة CIB Plus، لا يجمع مع خصومات أخرى | 10% with CIB Plus card, no stacking', 'CIBPLUS10', 'https://www.cibeg.com/en/personal/segments/plus', '2027-01-01 00:00:00+02'::timestamptz, 17),
    ('Sunrise Hotels', 'خصم 15% لحاملي CIB Plus على الحجز من الموقع الرسمي، اختار Rate Access/Corporate Code | 15% with CIB Plus, choose Rate Access/Corporate Code', 'SRCIBPLUS', 'https://www.sunrise-resorts.com/', '2027-01-01 00:00:00+02'::timestamptz, 18),
    ('Sunrise Hotels', 'خصم 17% على الإقامة ببطاقات QNB المحددة: Visa Gold/Platinum/Signature/Infinite أو Mastercard Titanium/World Elite | 17% off accommodation with eligible QNB cards', 'SRQNB', 'https://www.sunrise-resorts.com/', '2027-01-01 00:00:00+02'::timestamptz, 19),
    ('Sunrise Hotels', 'عرض نهاية السنة لحد 25% في مصر وزنجبار، احجز قبل 20 ديسمبر | End-of-year sale up to 25%, book before Dec 20', null, 'https://www.sunrise-resorts.com/offers-packages', '2026-12-20 00:00:00+02'::timestamptz, 20)
)
insert into public.coupons(store,title,code,url,region,expires_at,active,sort)
select o.store,o.title,o.code,o.url,'EG',o.expires_at,true,o.sort from offers o
where o.expires_at > now()
and not exists (
  select 1 from public.coupons c
  where lower(trim(c.store))=lower(trim(o.store))
  and ((o.code is not null and upper(trim(c.code))=upper(trim(o.code)))
    or (o.code is null and c.code is null and c.url=o.url))
)
on conflict do nothing;
select count(*) as active_december_offers from public.coupons
where active and region='EG' and expires_at>now()
and (code in ('CIBPLUS10','SRCIBPLUS','SRQNB') or url='https://www.sunrise-resorts.com/offers-packages');
