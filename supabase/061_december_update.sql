-- 061: December update to every user: a message from "قطعتك" (with a phone push) and an email.
-- Both go once per person, so this file is safe to rerun.
create table if not exists public.email_campaign_sends (
  campaign text not null,
  user_id  uuid not null references public.profiles(id) on delete cascade,
  sent_at  timestamptz not null default now(),
  primary key (campaign, user_id)
);
alter table public.email_campaign_sends enable row level security;
revoke all on public.email_campaign_sends from anon, authenticated;

-- In-app message (+ push "قطعتك: …" on the phone) in each person's language.
do $$
declare r record;
begin
  for r in select p.id, p.name, p.locale from public.profiles p
            where not p.is_banned
              and not exists (select 1 from public.support_messages s where s.user_id = p.id and s.kind = 'dec_update')
  loop
    perform private.auto_message(r.id, 'dec_update', case when r.locale = 'en' then
      '🎁 Real discount coupons are now live on Qetaatak! Codes for Amazon, Carrefour, Talabat and more — open Offers → Coupons and use them before they expire.' || E'\n\n' ||
      '📂 New sections: Travel & tickets ✈️, Trips & outings 🏖️, Pet care 🐾, Help nearby 🛠️, Rides 🚗, Jobs 💼 and Lessons 🎓.' || E'\n' ||
      '🎮 6 free games inside the app.' || E'\n' ||
      '🌐 Our website is live: qetaatak.com' || E'\n\n' ||
      'Follow us on Instagram from Contact us and get 10 points: instagram.com/qetaatak'
    else
      '🎁 يا ' || private.first_name(r.name) || '، فعّلنا كوبونات خصم حقيقية! أكواد لأمازون وكارفور وطلبات وغيرهم. ادخل عروض ← كوبونات واستخدمها قبل ما تخلص.' || E'\n\n' ||
      '📂 أقسام جديدة: سفر وتذاكر ✈️، خروجات ورحلات 🏖️، رعاية الحيوانات 🐾، ساعدني في منطقتي 🛠️، مشاوير 🚗، وظائف 💼 ودروس 🎓.' || E'\n' ||
      '🎮 ٦ ألعاب ببلاش جوه التطبيق.' || E'\n' ||
      '🌐 موقعنا شغال: qetaatak.com' || E'\n\n' ||
      'تابعنا على إنستجرام من "تواصل معانا" وخد 10 نقط: instagram.com/qetaatak' end);
  end loop;
end $$;

-- Email to everyone (the notify function skips people who turned emails off and anyone already sent).
do $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_secret';
  if v_url is not null and v_secret is not null then
    perform net.http_post(
      url := v_url || '/functions/v1/notify',
      body := jsonb_build_object('type', 'december_update_email', 'limit', 200),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret),
      timeout_milliseconds := 150000);
  end if;
end $$;

select (select count(*) from public.support_messages where kind = 'dec_update') as messages,
       (select count(*) from public.device_tokens) as device_tokens;
