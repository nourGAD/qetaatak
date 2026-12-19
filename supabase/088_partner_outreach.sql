-- Partner intro emails (one per company), sara's pending starter reward, and a preview to the founder. Safe to rerun.
create table if not exists public.partner_outreach (
  id         bigserial primary key,
  email      text not null unique,
  org        text not null,
  country    text,
  segment    text,
  lang       text not null default 'ar' check (lang in ('ar', 'en')),
  status     text,
  sent_at    timestamptz,
  created_at timestamptz not null default now()
);
alter table public.partner_outreach enable row level security;
revoke all on public.partner_outreach from public, anon, authenticated;
grant select, insert, update on public.partner_outreach to service_role;
grant usage, select on sequence public.partner_outreach_id_seq to service_role;

-- sara elhawary claimed "starter" on 13 Dec before rewards were automatic.
do $$
declare u uuid; v timestamptz;
begin
  select c.user_id into u from public.reward_claims c join public.profiles p on p.id = c.user_id
   where c.reward = 'starter' and p.name = 'sara elhawary' and not p.is_store limit 1;
  if u is not null then
    v := private.grant_store(u, 30);
    perform private.auto_message(u, 'reward_starter',
      'مبروك يا ' || (select private.first_name(name) from public.profiles where id = u) || ' 🎉' || E'\n\n'
      || 'مكافأة مهمة البداية اتفعّلت: متجرك الموثّق شغال لحد ' || to_char(v at time zone 'Africa/Cairo', 'DD/MM/YYYY')
      || ' ✅' || E'\n' || 'متأسفين على التأخير، وشكراً إنك معانا 🙏' || E'\n' || 'فريق قطعتك');
  end if;
end $$;

-- Preview of both versions to the founder.
insert into public.partner_outreach (email, org, country, segment, lang)
values ('nour0gad@gmail.com', 'معامل تجربة (معاينة)', 'EG', 'health', 'ar')
on conflict (email) do update set sent_at = null, status = null;

select private.call_notify_long(jsonb_build_object('type', 'partner_outreach', 'limit', 5));

select json_build_object(
  'outreach', (select json_agg(json_build_object('email', email, 'status', status, 'sent', sent_at)) from public.partner_outreach),
  'sara', (select json_build_object('store', is_store, 'until', store_until) from public.profiles where name = 'sara elhawary'));
