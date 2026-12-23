-- Launch period (everything free until a date), points for community activity, monthly invite contest. Safe to rerun.

-- 1) Launch period: featuring, a verified store and bump packs are granted free and at once.
insert into public.app_config (key, value) values ('launch', jsonb_build_object(
  'free_until', '2027-01-31',
  'prize_ar', '🥇🥈🥉 أكتر 3 يجيبوا أصحاب الشهر ده: متجر موثّق 3 شهور ببلاش + جوايز مفاجأة 🎁',
  'prize_en', '🥇🥈🥉 Top 3 inviters this month: a free verified store for 3 months + surprise prizes 🎁'))
on conflict (key) do nothing;

create or replace function private.launch_free()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(((select value->>'free_until' from public.app_config where key = 'launch')::date + 1) > now(), false);
$$;

-- Feature request → featured at once for free (7 days; once per ad per week).
create or replace function private.on_feature_request_msg()
returns trigger language plpgsql security definer set search_path = public as $$
declare t text; f timestamptz;
begin
  select title, featured_until into t, f from public.listings where id = new.listing_id;
  if private.launch_free() then
    if f is null or f < now() + interval '1 day' then
      update public.listings set featured_until = greatest(coalesce(featured_until, now()), now()) + interval '7 days' where id = new.listing_id;
    end if;
    update public.feature_requests set status = 'active' where id = new.id;
    perform private.auto_message(new.user_id, 'feature_on',
      '🎉 إعلانك «' || coalesce(t, '') || '» اتميّز ببلاش لمدة 7 أيام — هدية فترة الإطلاق ⭐' || E'\n'
      || 'هيظهر فوق في القسم والرئيسية. شارك إعلانك كصورة على واتساب وفيسبوك علشان يوصل لناس أكتر، وادعي أصحابك واكسب نقط ومزايا أكتر. فريق قطعتك');
    return new;
  end if;
  perform private.auto_message(new.user_id, 'feature_request',
    'وصلنا طلب تمييز إعلانك ⭐' || E'\n' || '«' || coalesce(t, '') || '»' || E'\n'
    || 'المدة: ' || new.days || ' يوم — السعر: ' || case new.days when 30 then 150 else 50 end || ' ج' || E'\n\n'
    || 'الدفع فودافون كاش أو إنستاباي: رد هنا أو كلّمنا واتساب 01099967350 ونبعتلك رقم التحويل.' || E'\n'
    || 'بعد التحويل ابعت صورة الإيصال هنا 📷 والإعلان هيتميّز على طول.' || E'\n' || 'فريق قطعتك');
  return new;
end; $$;

-- Store request → a verified store for 30 days at once (first request only).
create or replace function private.store_request_reply()
returns trigger language plpgsql security definer set search_path = public as $$
declare loc text; v_until timestamptz;
begin
  select locale into loc from public.profiles where id = new.user_id;
  if private.launch_free() and not exists (select 1 from public.store_requests r where r.user_id = new.user_id and r.id <> new.id) then
    v_until := private.grant_store(new.user_id, 30);
    update public.profiles set store_name = coalesce(nullif(store_name, ''), new.store_name) where id = new.user_id;
    perform private.auto_message(new.user_id, 'store_on', case when loc = 'en' then
      '🎉 Your store "' || new.store_name || '" is on — free for 30 days as a launch gift! 🏪' || E'\n' ||
      'Open your store page and choose its link (qetaatak.com/store/yourname), then share it with your customers.' || E'\n' ||
      'You now get the verified badge, unlimited ads and daily bumps. Store link: ' || coalesce(private.store_link(new.user_id), 'qetaatak.com')
    else
      '🎉 متجرك «' || new.store_name || '» اتفعّل ببلاش 30 يوم — هدية فترة الإطلاق 🏪' || E'\n' ||
      'افتح صفحة متجرك واختار اللينك بتاعه (qetaatak.com/store/اسمك) وشاركه مع زباينك.' || E'\n' ||
      'دلوقتي عندك علامة التوثيق، إعلانات بلا حدود ورفع يومي. لينك متجرك: ' || coalesce(private.store_link(new.user_id), 'qetaatak.com') end);
    return new;
  end if;
  perform private.auto_message(new.user_id, 'store_request', case when loc = 'en' then
    '🏪 We got your store request for "' || new.store_name || '"! Our coordinator will contact you on WhatsApp to turn it on.' || E'\n\n' ||
    '🎁 Can''t wait? Invite 3 friends to Qetaatak with your invite link (Points page) and we''ll turn your store on free for a day.'
  else
    '🏪 وصلنا طلب متجرك "' || new.store_name || '"! المنسق هيكلمك على واتساب للتفعيل.' || E'\n\n' ||
    '🎁 مستعجل؟ ابعت التطبيق لـ 3 أصحابك من رابط الدعوة بتاعك (صفحة النقاط)، وأول ما يسجلوا هنفعّلك المتجر يوم كامل ببلاش.' end);
  return new;
end $$;

-- Bump pack → 5 bumps at once (once a week).
create or replace function public.request_bump_pack()
returns void language plpgsql security definer set search_path = public as $$
declare rid bigint; total int;
begin
  if auth.uid() is null then raise exception 'permission denied' using errcode = '42501'; end if;
  if exists (select 1 from public.bump_requests where user_id = auth.uid() and created_at > now() - interval '1 day') then
    return;
  end if;
  if private.launch_free() and not exists (select 1 from public.bump_requests where user_id = auth.uid()
                                             and status = 'done' and created_at > now() - interval '7 days') then
    insert into public.bump_requests (user_id, price, status) values (auth.uid(), 0, 'done');
    insert into private.seller_wallet (user_id, bump_credits) values (auth.uid(), 5)
      on conflict (user_id) do update set bump_credits = private.seller_wallet.bump_credits + 5, updated_at = now()
      returning bump_credits into total;
    perform private.auto_message(auth.uid(), 'bump_on',
      '🎉 اتضافلك 5 مرات رفع ببلاش — هدية فترة الإطلاق ⬆️ (رصيدك ' || total || ')' || E'\n'
      || 'من صفحة إعلانك اختار «ارفع لفوق» في أي وقت. وتقدر تاخد باقة جديدة كل أسبوع. فريق قطعتك');
    return;
  end if;
  insert into public.bump_requests (user_id) values (auth.uid()) returning id into rid;
  perform private.auto_message(auth.uid(), 'bump_request',
    'وصلنا طلب باقة الرفع ⬆️' || E'\n' || '5 مرات رفع لفوق في أي وقت — السعر 30 ج' || E'\n\n'
    || 'الدفع فودافون كاش أو إنستاباي: رد هنا أو كلّمنا واتساب 01099967350 ونبعتلك رقم التحويل.' || E'\n'
    || 'بعد التحويل ابعت صورة الإيصال هنا 📷 والرصيد هيتضاف على طول.' || E'\n' || 'فريق قطعتك');
  perform private.call_notify(jsonb_build_object('type', 'bump_request', 'request_id', rid));
end; $$;

-- 2) Points also for taking part in the community: post 5 (up to 20 posts), like received 1 (up to 100),
--    comment written 1 (up to 50).
create or replace function private.points_of(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  with c as (
    select
      (select count(*) from public.listings l where l.seller_id = p_user and l.status <> 'removed')::int as listings,
      (select count(*) from public.profile_private r where r.referred_by = p_user)::int as invites,
      (select coalesce(phone_verified, false) from public.profiles where id = p_user) as phone_ok,
      (select count(*) from public.seller_reviews v where v.seller_id = p_user)::int as reviews,
      (select count(*) from public.social_follows f where f.user_id = p_user)::int as follows,
      least((select count(*) from public.posts p where p.user_id = p_user and p.status = 'active' and not p.as_brand), 20)::int as posts,
      least((select coalesce(sum(p.like_count), 0) from public.posts p where p.user_id = p_user and p.status = 'active' and not p.as_brand), 100)::int as likes,
      least((select count(*) from public.post_comments k where k.user_id = p_user and k.status = 'active' and not k.as_brand), 50)::int as comments
  )
  select jsonb_build_object(
    'listings', listings, 'invites', invites, 'phone_verified', phone_ok, 'reviews', reviews, 'follows', follows,
    'posts', posts, 'likes', likes, 'comments', comments,
    'followed', coalesce((select jsonb_agg(platform) from public.social_follows where user_id = p_user), '[]'::jsonb),
    'points', listings * 10 + invites * 50 + (case when phone_ok then 20 else 0 end) + reviews * 5 + follows * 10
              + posts * 5 + likes + comments,
    'claimed', coalesce((select jsonb_agg(reward) from public.reward_claims where user_id = p_user), '[]'::jsonb))
  from c;
$$;

-- 3) Monthly invite contest: top 10 this month and my place.
create or replace function public.invite_leaderboard()
returns jsonb language sql stable security definer set search_path = public as $$
  with m as (
    select r.referred_by as uid, count(*)::int as n, max(r.referred_at) as last_at
      from public.profile_private r
     where r.referred_by is not null and r.referred_at >= date_trunc('month', now() at time zone 'Africa/Cairo')
     group by r.referred_by
  ), ranked as (
    select m.*, rank() over (order by n desc, last_at asc) as pos from m
  )
  select jsonb_build_object(
    'top', coalesce((select jsonb_agg(jsonb_build_object('pos', r.pos, 'n', r.n,
              'name', coalesce(nullif(p.store_name, ''), split_part(coalesce(p.name, 'مستخدم'), ' ', 1)),
              'avatar', p.avatar_url, 'me', r.uid = auth.uid()) order by r.pos)
             from (select * from ranked order by pos limit 10) r join public.profiles p on p.id = r.uid), '[]'::jsonb),
    'me_n', coalesce((select n from ranked where uid = auth.uid()), 0),
    'me_pos', (select pos from ranked where uid = auth.uid()),
    'ends', (date_trunc('month', now() at time zone 'Africa/Cairo') + interval '1 month' - interval '1 day')::date,
    'prize_ar', (select value->>'prize_ar' from public.app_config where key = 'launch'),
    'prize_en', (select value->>'prize_en' from public.app_config where key = 'launch'));
$$;
grant execute on function public.invite_leaderboard() to anon, authenticated;

-- The launch gift is also a headline feature (quiet).
insert into public.app_features (sort, announce, emoji, title_ar, title_en, body_ar, body_en) values
 (-1, false, '🎉', 'فترة الإطلاق: كله ببلاش', 'Launch period: everything free',
  'لحد ٣١ يناير: اطلب تمييز إعلانك يتميّز على طول ببلاش 7 أيام، واطلب متجر موثّق يتفعّل ببلاش 30 يوم، وخد 5 مرات رفع ببلاش كل أسبوع. وادعي أصحابك وادخل مسابقة الشهر — أكتر 3 بياخدوا متجر 3 شهور وجوايز.',
  'Until January 31: request featuring and your ad is featured free for 7 days, request a verified store and it''s on free for 30 days, and get 5 free bumps every week. Invite friends and join the monthly contest — the top 3 win a 3-month store and prizes.')
on conflict (title_ar) do nothing;
update public.posts set created_at = now() - interval '43 days' where section = 'qetaatak' and body like '🎉 فترة الإطلاق%';

select json_build_object('launch', private.launch_free(), 'board', public.invite_leaderboard());
