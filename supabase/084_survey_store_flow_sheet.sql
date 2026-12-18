-- 084: (1) a feedback survey message a day after someone starts using the app,
-- (2) store requests: phone + answers, an automatic reply with the perks, and a 1-day free store
--     after inviting 3 people, (3) the offers sheet reports why rows were skipped, and refreshes now.
-- Safe to rerun.

-- (1) Feedback survey, from قطعتك, once per person, 24 hours after they joined (if they used the app).
create or replace function private.send_feedback_surveys()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  for r in select p.id, p.name, p.locale from public.profiles p
            where p.created_at between now() - interval '10 days' and now() - interval '24 hours'
              and p.last_seen_at is not null and not coalesce(p.is_banned, false)
              and not exists (select 1 from public.support_messages s where s.user_id = p.id and s.kind = 'feedback_survey')
            order by p.created_at limit 50
  loop
    perform private.auto_message(r.id, 'feedback_survey', case when r.locale = 'en' then
      'Hi ' || private.first_name(r.name) || ' 👋' || E'\n\n' ||
      'Thank you so much for joining Qetaatak — we''re really glad to have you!' || E'\n\n' ||
      'We''d love your opinion on a few things, if you have a minute:' || E'\n' ||
      '1. How did you hear about us, and how did you find the app?' || E'\n' ||
      '2. What do you think of the app and the website in general?' || E'\n' ||
      '3. What did you like most?' || E'\n' ||
      '4. What could we do or improve?' || E'\n\n' ||
      'Your opinion really matters and helps us give you a better experience 🙏' || E'\n' ||
      'Just reply here. And if you ever need anything, we''re always here.' || E'\n' ||
      'The Qetaatak team'
    else
      'أهلاً ' || private.first_name(r.name) || ' 👋' || E'\n\n' ||
      'شكراً جداً إنك معانا، بجد مبسوطين إنك في قطعتك!' || E'\n\n' ||
      'وكنا حابين نعرف رأيك في كام حاجة، لو عندك دقيقة:' || E'\n' ||
      '1. عرفتنا منين؟ وإزاي وصلت للأبليكيشن وسجلت فيه؟' || E'\n' ||
      '2. إيه رأيك في الأبليكيشن والويب بشكل عام؟' || E'\n' ||
      '3. إيه أكتر حاجة شدتك لينا؟' || E'\n' ||
      '4. إيه اللي شايف إننا ممكن نعمله أو نحسّنه أكتر؟' || E'\n\n' ||
      'رأيك يفرق معانا جداً، وأي ملاحظة هتساعدنا نطور ونقدم لك تجربة أحسن 🙏' || E'\n' ||
      'رد هنا على طول. ولو احتجت أي حاجة إحنا موجودين دايماً.' || E'\n' ||
      'فريق قطعتك' end);
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function private.send_feedback_surveys() from public, anon, authenticated;
do $$ begin
  perform cron.unschedule('feedback-surveys') where exists (select 1 from cron.job where jobname = 'feedback-surveys');
  -- Hourly, between 10:00 and 21:00 Cairo.
  perform cron.schedule('feedback-surveys', '20 8-19 * * *', $c$select private.send_feedback_surveys()$c$);
end $$;

-- (2) Store requests.
alter table public.store_requests add column if not exists phone text check (phone is null or char_length(phone) between 8 and 20);
alter table public.store_requests add column if not exists answers jsonb;
alter table public.store_requests add column if not exists trial_given boolean not null default false;

create or replace function private.store_request_reply()
returns trigger language plpgsql security definer set search_path = public as $$
declare loc text;
begin
  select locale into loc from public.profiles where id = new.user_id;
  perform private.auto_message(new.user_id, 'store_request', case when loc = 'en' then
    '🏪 We got your store request for "' || new.store_name || '"! Our coordinator will contact you on WhatsApp to agree on the price and turn it on.' || E'\n\n' ||
    'What you get as a store:' || E'\n' ||
    '• Your own store page with a link to share with customers' || E'\n' ||
    '• Your store name and a "Store" badge on all your ads' || E'\n' ||
    '• Bump your ads to the top every day instead of weekly' || E'\n' ||
    '• The verified badge, so buyers trust you more' || E'\n\n' ||
    '🎁 Can''t wait? Invite 3 friends to Qetaatak with your invite link (Points page) and we''ll turn your store on free for a day.'
  else
    '🏪 وصلنا طلب متجرك "' || new.store_name || '"! المنسق هيكلمك على واتساب تتفقوا على السعر والتفعيل.' || E'\n\n' ||
    'المزايا اللي هتاخدها كمتجر:' || E'\n' ||
    '• صفحة متجر برابط خاص بيك تشاركه مع زباينك' || E'\n' ||
    '• اسم متجرك وعلامة "متجر" على كل إعلاناتك' || E'\n' ||
    '• ترفع إعلاناتك لفوق كل يوم بدل كل أسبوع' || E'\n' ||
    '• علامة التوثيق، والناس بتثق فيك أكتر' || E'\n\n' ||
    '🎁 مستعجل؟ ابعت التطبيق لـ 3 أصحابك من رابط الدعوة بتاعك (صفحة النقاط)، وأول ما يسجلوا هنفعّلك المتجر يوم كامل ببلاش.' end);
  return new;
end $$;
drop trigger if exists store_request_reply on public.store_requests;
create trigger store_request_reply after insert on public.store_requests
for each row execute function private.store_request_reply();

-- 3 people joined with my invite after my store request → 1 free day as a store (once).
create or replace function private.store_trial_check()
returns trigger language plpgsql security definer set search_path = public as $$
declare req public.store_requests; n int;
begin
  if new.referred_by is null or new.referred_by is not distinct from old.referred_by then return new; end if;
  select * into req from public.store_requests
   where user_id = new.referred_by and status = 'pending' and not trial_given order by created_at desc limit 1;
  if req.id is null then return new; end if;
  select count(*) into n from public.profile_private where referred_by = new.referred_by and referred_at >= req.created_at;
  if n < 3 then return new; end if;
  update public.store_requests set trial_given = true where id = req.id;
  update public.profiles set is_store = true, store_name = coalesce(store_name, req.store_name),
         store_until = greatest(coalesce(store_until, now()), now()) + interval '1 day'
   where id = new.referred_by;
  return new;
end $$;
drop trigger if exists store_trial_check on public.profile_private;
create trigger store_trial_check after insert or update of referred_by on public.profile_private
for each row execute function private.store_trial_check();

-- (3) Offers sheet: why rows were skipped; refresh it now (Noon rows etc.).
alter table public.auto_deal_sources add column if not exists last_reasons jsonb;
do $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_secret';
  if v_url is not null and v_secret is not null then
    perform net.http_post(url := v_url || '/functions/v1/global-search', body := jsonb_build_object('kind', 'deals_auto'),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret),
      timeout_milliseconds := 150000);
  end if;
end $$;

select (select count(*) from cron.job where jobname = 'feedback-surveys') as survey_job;

-- (4) Our own noon code QATATAK: 10% off in Saudi Arabia and the UAE (not tried in Egypt yet).
with offers(store, title, url, region, sort) as (
  values
  ('noon', E'🎁 كود قطعتك الحصري: خصم 10% على نون السعودية\nQetaatak exclusive code: 10% off on noon Saudi Arabia', 'https://www.noon.com/saudi-ar/', 'SA', 1),
  ('noon', E'🎁 كود قطعتك الحصري: خصم 10% على نون الإمارات\nQetaatak exclusive code: 10% off on noon UAE', 'https://www.noon.com/uae-ar/', 'AE', 1)
)
insert into public.coupons(store, title, code, url, region, expires_at, active, sort)
select o.store, o.title, 'QATATAK', o.url, o.region, null, true, o.sort from offers o
where not exists (select 1 from public.coupons c where upper(c.code) = 'QATATAK' and c.region = o.region);
