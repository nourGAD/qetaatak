-- 139: seasonal look set from the server (no app update): app_config 'seasons' — colour, banner, decoration,
-- picked by date in the app. Plus the New Year greeting push at midnight Cairo time to everybody.
-- To change later: update app_config set value = '[...]' where key = 'seasons'. Safe to rerun.
insert into public.app_config (key, value) values ('seasons', '[
  {"id": "xmas-2026", "from": "2026-12-20T00:00:00+02:00", "to": "2027-01-01T00:00:00+02:00",
   "color": "#C92A2A", "emoji": "🎄", "decor": "snow",
   "ar": "كل سنة وانت طيب 🎄 عروض نهاية السنة وكوبونات جديدة في قطعتك",
   "en": "Season’s greetings 🎄 End-of-year deals and new coupons on Qetaatak"},
  {"id": "ny-2027", "from": "2027-01-01T00:00:00+02:00", "to": "2027-01-08T00:00:00+02:00",
   "color": "#B08900", "emoji": "🎉", "decor": "confetti",
   "ar": "سنة جديدة سعيدة 2027 🎉 ابدأ السنة ببيعة حلوة — افتح متجرك ببلاش",
   "en": "Happy New Year 2027 🎉 Start the year with a great sale — open your store free"}
]'::jsonb)
on conflict (key) do update set value = excluded.value;

-- Happy New Year at 00:00 Cairo (22:00 UTC on 31 Dec), once.
do $$ begin
  perform cron.unschedule('new-year-2027') where exists (select 1 from cron.job where jobname = 'new-year-2027');
  perform cron.schedule('new-year-2027', '0 22 31 12 *', $c$
    select private.call_notify(jsonb_build_object('type', 'season_push', 'action', 'home',
      'title_ar', 'سنة جديدة سعيدة 🎉', 'body_ar', 'كل سنة وانت طيب من قطعتك! 2027 تبقى سنة البيع والشرا الحلو — ابدأها بمتجرك المجاني 🎁',
      'title_en', 'Happy New Year 🎉', 'body_en', 'Happy 2027 from Qetaatak! Make it a year of great deals — start with your free store 🎁'));
    select cron.unschedule('new-year-2027');
  $c$);
end $$;

select json_build_object('seasons', (select jsonb_array_length(value) from public.app_config where key = 'seasons'),
                         'cron', (select count(*) from cron.job where jobname = 'new-year-2027'));
