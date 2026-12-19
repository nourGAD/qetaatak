-- How to edit / feature a listing: message after the first listing (and once to current sellers),
-- a payment message when someone asks to feature, and a message when featuring is switched on. Safe to rerun.

create or replace function private.listing_tips_text(p_name text)
returns text language sql immutable as $$
  select 'أهلاً يا ' || coalesce(nullif(p_name, ''), 'صديقنا') || ' 👋' || E'\n\n'
      || 'شكراً إنك نزّلت إعلانك على قطعتك 🙏 دي شوية حاجات هتفيدك:' || E'\n\n'
      || '✏️ تعديل الإعلان: حسابي ← إعلاناتي ← النقط (⋮) جنب الإعلان ← تعديل. تقدر تغيّر السعر والصور والوصف في أي وقت.' || E'\n'
      || '⭐ تمييز الإعلان: من نفس القايمة (⋮) ← "ميّز إعلانك" واختار 7 أيام (50 ج) أو 30 يوم (150 ج). الإعلان المميز بيظهر فوق في القسم وبيوصل لناس أكتر.' || E'\n'
      || '✅ لما تبيع: (⋮) ← "غيّر الحالة" ← مباع، عشان الناس متكلمكش على حاجة خلصت.' || E'\n'
      || '⬆️ ارفع إعلانك لأول القايمة: (⋮) ← "ارفع الإعلان لأول القايمة".' || E'\n'
      || '🔗 شارك إعلانك: افتح الإعلان ودوس زرار المشاركة وابعته على واتساب أو فيسبوك.' || E'\n\n'
      || 'ولو عندك أكتر من إعلان، اطلب "متجر موثّق" من حسابي ← متجري، هيبقالك صفحة ولينك باسمك.' || E'\n'
      || 'أي سؤال ابعتلنا هنا 💬' || E'\n' || 'فريق قطعتك';
$$;

-- After a seller's first listing.
create or replace function private.on_first_listing()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.listings where seller_id = new.seller_id and id <> new.id)
     and not exists (select 1 from public.support_messages where user_id = new.seller_id and kind = 'listing_tips') then
    perform private.auto_message(new.seller_id, 'listing_tips',
      private.listing_tips_text((select private.first_name(name) from public.profiles where id = new.seller_id)));
  end if;
  return new;
end; $$;
drop trigger if exists first_listing_tips on public.listings;
create trigger first_listing_tips after insert on public.listings
  for each row execute function private.on_first_listing();

-- Once to everyone who already has a listing.
do $$
declare u record;
begin
  for u in select distinct l.seller_id, p.name from public.listings l join public.profiles p on p.id = l.seller_id
            where not exists (select 1 from public.support_messages m where m.user_id = l.seller_id and m.kind = 'listing_tips')
  loop
    perform private.auto_message(u.seller_id, 'listing_tips', private.listing_tips_text(private.first_name(u.name)));
  end loop;
end $$;

-- Asked to feature: tell them how to pay.
create or replace function private.on_feature_request_msg()
returns trigger language plpgsql security definer set search_path = public as $$
declare t text;
begin
  select title into t from public.listings where id = new.listing_id;
  perform private.auto_message(new.user_id, 'feature_request',
    'وصلنا طلب تمييز إعلانك ⭐' || E'\n' || '«' || coalesce(t, '') || '»' || E'\n'
    || 'المدة: ' || new.days || ' يوم — السعر: ' || case new.days when 30 then 150 else 50 end || ' ج' || E'\n\n'
    || 'الدفع فودافون كاش أو إنستاباي: رد هنا أو كلّمنا واتساب 01099967350 ونبعتلك رقم التحويل.' || E'\n'
    || 'بعد التحويل ابعت صورة الإيصال هنا 📷 والإعلان هيتميّز على طول.' || E'\n' || 'فريق قطعتك');
  return new;
end; $$;
drop trigger if exists feature_request_msg on public.feature_requests;
create trigger feature_request_msg after insert on public.feature_requests
  for each row execute function private.on_feature_request_msg();

-- Admin switches featuring on: tell the seller, and close their pending request.
create or replace function public.admin_feature_listing(p_listing_id bigint, p_days int)
returns void language plpgsql security definer set search_path = public as $$
declare l public.listings;
begin
  perform private.assert_admin();
  update public.listings
     set featured_until = case when p_days <= 0 then null
                               else greatest(coalesce(featured_until, now()), now()) + make_interval(days => p_days) end
   where id = p_listing_id
  returning * into l;
  if l.id is not null and p_days > 0 then
    update public.feature_requests set status = 'active' where listing_id = l.id and status = 'pending';
    perform private.auto_message(l.seller_id, 'feature_on',
      'إعلانك بقى مميز ⭐' || E'\n' || '«' || l.title || '»' || E'\n'
      || 'هيظهر فوق في القسم لحد ' || to_char(l.featured_until at time zone 'Africa/Cairo', 'DD/MM/YYYY') || E'\n'
      || 'شارك اللينك عشان يوصل لناس أكتر: https://qetaatak.com/l/' || l.id || E'\n' || 'فريق قطعتك');
  end if;
end; $$;
revoke all on function public.admin_feature_listing(bigint, int) from public, anon;
grant execute on function public.admin_feature_listing(bigint, int) to authenticated;

-- Awin: Zenvy (joined), link-only offer for every country.
insert into public.coupons (store, title, code, url, region, source, kind, sort)
select 'Zenvy', 'Zenvy — رقابة أبوية وتنظيم وقت الشاشة للعيلة كلها، جرّبه 7 أيام مجاناً', null,
       'https://www.awin1.com/cread.php?awinmid=132324&awinaffid=3189285', null, 'awin_manual', 'coupon', 5
 where not exists (select 1 from public.coupons where url = 'https://www.awin1.com/cread.php?awinmid=132324&awinaffid=3189285');

select json_build_object('zenvy', (select count(*) from public.coupons where store = 'Zenvy'), 'tips_sent', (select count(*) from public.support_messages where kind = 'listing_tips'));
