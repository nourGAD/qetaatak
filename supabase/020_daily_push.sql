-- 020: one daily notification to everybody with the app (also people without an account),
-- to bring them back: a new section, a feature, or an invitation to create an account.
-- The app subscribes to FCM topics news_<lang>, and guests_<lang> while logged out.
-- Every other day logged-out people get a "create an account" message instead.

create table if not exists public.daily_pushes (
  id           bigserial primary key,
  audience     text not null default 'all' check (audience in ('all', 'guests')),
  title_ar     text not null,
  body_ar      text not null,
  title_en     text,
  body_en      text,
  action       text not null default 'home', -- home, lessons, deals, jobs, games, garage, sell, signup, search:<q>, category:<id>
  active       boolean not null default true,
  sort         int not null default 100,
  last_sent_at timestamptz,
  sent_count   int not null default 0,
  created_at   timestamptz not null default now()
);
alter table public.daily_pushes enable row level security;
drop policy if exists "daily pushes admin" on public.daily_pushes;
create policy "daily pushes admin" on public.daily_pushes for all
  using (coalesce((select is_admin from public.profiles where id = auth.uid()), false))
  with check (coalesce((select is_admin from public.profiles where id = auth.uid()), false));
grant select, insert, update, delete on public.daily_pushes to authenticated;
grant usage on sequence public.daily_pushes_id_seq to authenticated;

-- Starting messages (only once).
insert into public.daily_pushes (audience, title_ar, body_ar, title_en, body_en, action, sort)
select * from (values
  ('all', '✨ اكتب إعلانك من صورة', 'صوّر الحاجة اللي عايز تبيعها والذكاء الاصطناعي يكتب العنوان والوصف ويقترح السعر', '✨ Write your ad from a photo', 'Snap what you want to sell and AI writes the title, description and a price', 'sell', 10),
  ('all', '🏷️ عروض جديدة النهارده', 'عروض مطاعم وسوبر ماركت وجيم من وفرها وكارفور، اتفرّج قبل ما تخلص', '🏷️ New offers today', 'Restaurant, supermarket and gym offers from Waffarha and Carrefour', 'deals', 20),
  ('all', '💰 قبل ما تشتري، قارن السعر', 'دوّر على أي منتج وشوف سعره في أمازون ونون وجوميا وB.TECH في مكان واحد', '💰 Compare before you buy', 'Search any product and see Amazon, noon, Jumia and B.TECH in one place', 'home', 30),
  ('all', '📚 قسم الدروس والمجموعات', 'لاقي مدرس خصوصي أو اعمل مجموعة مذاكرة مع طلبة في منطقتك', '📚 Lessons & study groups', 'Find a private tutor or start a study group near you', 'lessons', 40),
  ('all', '💼 وظايف جديدة', 'وظايف من كل مصر، وكمان تقدر تنزّل إعلان وظيفة لشركتك ببلاش', '💼 New jobs', 'Jobs from all over Egypt, and post your own job ad for free', 'jobs', 50),
  ('all', '🚗 جراجي', 'سجّل عربيتك ويجيلك إشعار أول ما قطعة غيار ليها تنزل', '🚗 My Garage', 'Save your car and get notified when parts for it are listed', 'garage', 60),
  ('all', '⚡ قسم الكهرباء والمواتير', 'مواتير وطلمبات وكابلات ولوحات ومولدات، بيع واشتري من غير عمولة', '⚡ Electrical & motors', 'Motors, pumps, cables, panels and generators, no commission', 'home', 70),
  ('all', '🎟️ أكواد خصم أمازون', 'أكواد خصم زيادة على أسعار أمازون، انسخ الكود واشتري', '🎟️ Amazon promo codes', 'Extra discount codes on top of Amazon prices', 'deals', 80),
  ('all', '♟️ عندك 5 دقايق؟', 'العب شطرنج أو 2048 أو الثعبان، ونافس في لوحة الأبطال', '♟️ Got 5 minutes?', 'Play chess, 2048 or snake and climb the leaderboard', 'games', 90),
  ('all', '🏗️ مواد بناء ومكن صناعي', 'أسمنت وحديد وطوب ومكن خياطة وCNC، كل ده في قطعتك', '🏗️ Building materials & machines', 'Cement, rebar, bricks, sewing and CNC machines', 'home', 100),
  ('guests', '👋 سجّل في 30 ثانية', 'إيميل وباسورد بس، وتقدر تكلّم البايعين وتنزّل إعلانات ببلاش', '👋 Sign up in 30 seconds', 'Just an email and password to chat with sellers and post ads for free', 'signup', 10),
  ('guests', '💬 عايز تكلّم البايع؟', 'اعمل حساب ببلاش وابعت للبايع على الشات أو واتساب مباشرة', '💬 Want to contact a seller?', 'Create a free account to chat or WhatsApp sellers directly', 'signup', 20),
  ('guests', '🔔 متفوّتش أي عرض', 'سجّل واحفظ بحثك، ويجيلك إشعار أول ما اللي بتدوّر عليه ينزل', '🔔 Never miss a deal', 'Sign up and save your search to get notified when it is listed', 'signup', 30),
  ('guests', '💸 بيع حاجتك القديمة', 'اعمل حساب ونزّل إعلانك في دقيقة، والذكاء الاصطناعي يكتبه من الصورة', '💸 Sell your old stuff', 'Create an account and post an ad in a minute, AI writes it from a photo', 'signup', 40)
) v(audience, title_ar, body_ar, title_en, body_en, action, sort)
where not exists (select 1 from public.daily_pushes);

create or replace function private.daily_push()
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.call_notify(jsonb_build_object('type', 'daily_push'));
end; $$;

-- Every day at 17:00 Cairo (15:00 UTC).
do $$ begin
  perform cron.unschedule('daily-push') where exists (select 1 from cron.job where jobname = 'daily-push');
  perform cron.schedule('daily-push', '0 15 * * *', 'select private.daily_push()');
end $$;

-- Admin: send today's message now (for testing).
create or replace function public.admin_send_daily_push()
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  perform private.daily_push();
end; $$;
revoke execute on function public.admin_send_daily_push() from public, anon;
grant execute on function public.admin_send_daily_push() to authenticated;

-- Notifications can take more than pg_net's default 5 seconds: wait up to 60.
create or replace function private.call_notify(payload jsonb)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare
  v_url    text;
  v_secret text;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_secret';
  if v_url is null or v_secret is null then
    return; -- emails not configured yet: do nothing
  end if;
  perform net.http_post(
    url     := v_url || '/functions/v1/notify',
    body    := payload,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret),
    timeout_milliseconds := 60000
  );
end; $$;
