-- 042: automatic welcome messages from "قطعتك" on sign-up, points, ranks and rewards.

-- ---------- Welcome messages (sent as "قطعتك" right after the account is created) ----------
create or replace function private.welcome_messages(p_name text, p_code text)
returns text[] language sql immutable as $$
  select array[
    'أهلاً بيك في قطعتك يا ' || coalesce(nullif(split_part(trim(coalesce(p_name, '')), ' ', 1), ''), 'صاحبنا') || ' 👋' || E'\n' ||
    'إحنا فريق قطعتك، ومبسوطين إنك معانا! قطعتك هو المكان اللي تبيع وتشتري وتطلب فيه أي حاجة في مصر، ببلاش.' || E'\n\n' ||
    'أهم الأقسام:' || E'\n' ||
    '🚗 عربيات وقطع غيار' || E'\n' ||
    '📱 موبايلات وإلكترونيات وأجهزة منزلية' || E'\n' ||
    '🏠 عقارات، وأثاث وفرش' || E'\n' ||
    '👗 أزياء وموضة، وعناية وجمال، وأطفال' || E'\n' ||
    '💼 وظائف، وتعليم وكورسات' || E'\n' ||
    '🛠️ خدمات وصنايعية، وساعدني في منطقتي (تصليح، تركيب، جنينة، مشاوير)' || E'\n' ||
    '🚙 مشاوير وتوصيل، وخروجات ورحلات، وسفر وتذاكر' || E'\n' ||
    '🐾 حيوانات أليفة، ورعاية الحيوانات وأنت مسافر' || E'\n' ||
    '🍲 أكل بيتي، وفواكه وخضار، ولحوم وألبان' || E'\n' ||
    '🧱 بناء وتشطيبات، ومعدات، ومكن صناعي' || E'\n' ||
    '🎁 ببلاش، وعروض وخصومات' || E'\n' ||
    'وأقسام تانية كتير تلاقيها في الصفحة الرئيسية.',

    'إزاي تستفيد من قطعتك ✨' || E'\n' ||
    '• نزّل إعلانك ببلاش في دقيقة، سواء بتبيع أو بتطلب حاجة محتاجها' || E'\n' ||
    '• دوّر مرة واحدة يطلعلك إعلانات الناس وأسعار المتاجر الكبيرة، وقارن بينهم' || E'\n' ||
    '• قسم "أقل من 100 / 200 / 500 جنيه" للحاجات الرخيصة' || E'\n' ||
    '• فعّل تنبيه على أي حاجة بتدور عليها، وأول ما تنزل يوصلك إشعار' || E'\n' ||
    '• كلّم البايع شات من غير ما تدي رقمك' || E'\n' ||
    '• أكّد رقمك على واتساب وخد علامة "رقم متأكد" عشان الناس تثق فيك' || E'\n' ||
    '• صفحة سفر تقارن أسعار الطيران والأتوبيسات والقطارات والفنادق',

    'عندنا عرض ليك 🎁' || E'\n' ||
    'اعمل حاجتين بس:' || E'\n' ||
    '1️⃣ ادعي 3 من أصحابك، ويكتبوا كود الدعوة بتاعك وهما بيسجّلوا: ' || coalesce(p_code, '') || E'\n' ||
    '   (الكود والزرار بتاع المشاركة في "حسابي ← ادعي صحابك")' || E'\n' ||
    '2️⃣ انزل أول بوست في أي قسم، بيع أو طلب' || E'\n\n' ||
    'وساعتها نفعّلك متجر موثّق مجاناً وتبقى "شريك قطعتك" دايماً، وده بيظهر جنب اسمك في كل إعلاناتك 🤝' || E'\n' ||
    'لما تخلّص المهمة ادخل "حسابي ← نقاطي ورتبتي" واضغط "اطلب المكافأة".',

    'نقاطك ورتبتك 🏆' || E'\n' ||
    'كل حاجة بتعملها في قطعتك بتجمّعلك نقط:' || E'\n' ||
    '• كل إعلان تنزّله: 10 نقط' || E'\n' ||
    '• كل صاحب يسجّل بكودك: 50 نقطة' || E'\n' ||
    '• تأكيد رقمك: 20 نقطة' || E'\n' ||
    '• كل تقييم ياخده حسابك: 5 نقط' || E'\n\n' ||
    'والرتب والمكافآت:' || E'\n' ||
    '🥉 برونزي (100 نقطة): إعلان مميز مجاني 3 أيام' || E'\n' ||
    '🥈 فضي (300 نقطة): متجر شهر مجاناً' || E'\n' ||
    '🥇 ذهبي (700 نقطة): متجر 3 شهور مجاناً' || E'\n' ||
    '💎 شريك قطعتك (1500 نقطة): متجر دايم مجاناً وأولوية في الظهور' || E'\n\n' ||
    'تابع نقطك من "حسابي ← نقاطي ورتبتي". ولو عندك أي سؤال، ابعتلنا هنا في أي وقت 💬'
  ];
$$;

create or replace function private.send_welcome(p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
declare p public.profiles; m text; t timestamptz := now();
begin
  select * into p from public.profiles where id = p_user;
  if p.id is null then return; end if;
  if exists (select 1 from public.support_messages where user_id = p_user and from_app and sent_by is null) then return; end if;
  foreach m in array private.welcome_messages(p.name, p.invite_code) loop
    insert into public.support_messages (user_id, from_app, sent_by, body, created_at) values (p_user, true, null, m, t);
    t := t + interval '1 second';
  end loop;
end; $$;

create or replace function private.on_profile_welcome()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    perform private.send_welcome(new.id);
  exception when others then null; -- a welcome message must never stop a sign-up
  end;
  return new;
end; $$;
drop trigger if exists profiles_welcome_messages on public.profiles;
create trigger profiles_welcome_messages after insert on public.profiles
  for each row execute function private.on_profile_welcome();

-- Admin: send the welcome messages to existing users who never got them.
create or replace function public.admin_send_welcome_all()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  perform private.assert_admin();
  for r in select p.id from public.profiles p
            where not p.is_banned
              and not exists (select 1 from public.support_messages s where s.user_id = p.id and s.from_app and s.sent_by is null)
  loop
    perform private.send_welcome(r.id);
    n := n + 1;
  end loop;
  return n;
end; $$;

-- ---------- Points, ranks and rewards ----------
create table if not exists public.reward_claims (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  reward     text not null,
  created_at timestamptz not null default now(),
  primary key (user_id, reward)
);
alter table public.reward_claims enable row level security;
revoke all on public.reward_claims from anon, authenticated;

create or replace function private.points_of(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  with c as (
    select
      (select count(*) from public.listings l where l.seller_id = p_user and l.status <> 'removed')::int as listings,
      (select count(*) from public.profile_private r where r.referred_by = p_user)::int as invites,
      (select coalesce(phone_verified, false) from public.profiles where id = p_user) as phone_ok,
      (select count(*) from public.seller_reviews v where v.seller_id = p_user)::int as reviews
  )
  select jsonb_build_object(
    'listings', listings, 'invites', invites, 'phone_verified', phone_ok, 'reviews', reviews,
    'points', listings * 10 + invites * 50 + (case when phone_ok then 20 else 0 end) + reviews * 5,
    'claimed', coalesce((select jsonb_agg(reward) from public.reward_claims where user_id = p_user), '[]'::jsonb))
  from c;
$$;

create or replace function public.my_points()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then return null; end if;
  return private.points_of(auth.uid());
end; $$;

-- Asks the team for a reward the user has reached: saved once, and sent to the admins as a message to "قطعتك".
create or replace function public.claim_reward(p_reward text)
returns void language plpgsql security definer set search_path = public as $$
declare pts jsonb := private.points_of(auth.uid()); need int; label text; mid bigint;
begin
  if auth.uid() is null then raise exception 'login'; end if;
  case p_reward
    when 'starter' then
      if (pts->>'invites')::int < 3 or (pts->>'listings')::int < 1 then raise exception 'not_yet'; end if;
      label := 'مهمة البداية (3 أصحاب + أول إعلان): متجر موثّق مجاناً + شريك قطعتك';
    when 'bronze' then need := 100;  label := 'برونزي: إعلان مميز مجاني 3 أيام';
    when 'silver' then need := 300;  label := 'فضي: متجر شهر مجاناً';
    when 'gold'   then need := 700;  label := 'ذهبي: متجر 3 شهور مجاناً';
    when 'partner' then need := 1500; label := 'شريك قطعتك: متجر دايم مجاناً';
    else raise exception 'bad_reward';
  end case;
  if need is not null and (pts->>'points')::int < need then raise exception 'not_yet'; end if;
  insert into public.reward_claims (user_id, reward) values (auth.uid(), p_reward)
    on conflict do nothing;
  if not found then raise exception 'already'; end if;
  insert into public.support_messages (user_id, from_app, sent_by, body)
    values (auth.uid(), false, auth.uid(), '🎁 طلب مكافأة: ' || label || E'\n' || 'نقطي: ' || (pts->>'points'))
    returning id into mid;
  perform private.call_notify(jsonb_build_object('type', 'support_to_admin', 'message_id', mid));
end; $$;

do $$
declare f text;
begin
  foreach f in array array['admin_send_welcome_all()', 'my_points()', 'claim_reward(text)']
  loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
