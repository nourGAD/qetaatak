-- 029: car searches now use car sites (Hatla2ee, ContactCars, Dubizzle, OpenSooq, YallaMotor).
-- Remove toy cars saved earlier and forget old car searches so the next tap searches the car sites.
delete from public.external_products p
 where p.title ~* '(لعب|toy|ريموت|remote control|diecast|die-cast|die cast|مجسم|scale model|1[:/][0-9]{2}|hot ?wheels|lego|ليجو|majorette|bburago|maisto|miniature|ride[- ]on|اطفال|أطفال|kids)'
   and (p.category_id in (select public.category_subtree((select id from public.categories where name_en = 'Vehicles' and parent_id is null order by id limit 1)))
        or p.query ~* '(عربي|سيار|تويوتا|toyota|هيونداي|hyundai|كيا|kia|نيسان|nissan|شيفرولي|chevrolet|مرسيدس|mercedes|bmw|فيات|fiat|رينو|بيجو|سكودا|اوبل|ميتسوبيشي|سوزوكي|هوندا|فولكس|شيري|byd|جيلي|فورد|مازدا|كورولا|النترا|توسان|سيراتو|لانسر|car)');

delete from public.external_search_cache
 where query ~* '(عربي|سيار|موتوسيكل|تويوتا|toyota|هيونداي|hyundai|كيا|kia|نيسان|nissan|شيفرولي|chevrolet|مرسيدس|mercedes|bmw|فيات|fiat|رينو|بيجو|سكودا|اوبل|ميتسوبيشي|سوزوكي|هوندا|فولكس|شيري|byd|جيلي|فورد|مازدا|كورولا|النترا|توسان|سيراتو|لانسر|\mcars?\M)';
