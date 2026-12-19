-- Rewards switch on by themselves when claimed, with a message to the user and a note to the admins. Safe to rerun.
create or replace function private.grant_store(p_user uuid, p_days int)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare v_until timestamptz;
begin
  update public.profiles set is_store = true, verified = true,
    store_until = case
      when p_days is null then null                                    -- forever
      when is_store and store_until is null then null                  -- already forever
      else greatest(coalesce(store_until, now()), now()) + make_interval(days => p_days) end
   where id = p_user
  returning store_until into v_until;
  return v_until;
end; $$;

create or replace function public.claim_reward(p_reward text)
returns void language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  pts jsonb := private.points_of(auth.uid());
  need int; label text; msg text; mid bigint; v_until timestamptz; v_listing bigint; v_name text;
begin
  if me is null then raise exception 'login'; end if;
  case p_reward
    when 'starter' then
      if (pts->>'invites')::int < 3 or (pts->>'listings')::int < 1 then raise exception 'not_yet'; end if;
      label := 'مهمة البداية: متجر موثّق شهر + شريك قطعتك';
    when 'bronze'  then need := 100;  label := 'برونزي: إعلان مميز 3 أيام';
    when 'silver'  then need := 300;  label := 'فضي: متجر شهر مجاناً';
    when 'gold'    then need := 700;  label := 'ذهبي: متجر 3 شهور مجاناً';
    when 'partner' then need := 1500; label := 'شريك قطعتك: متجر دايم مجاناً';
    else raise exception 'bad_reward';
  end case;
  if need is not null and (pts->>'points')::int < need then raise exception 'not_yet'; end if;
  insert into public.reward_claims (user_id, reward) values (me, p_reward) on conflict do nothing;
  if not found then raise exception 'already'; end if;

  select private.first_name(name) into v_name from public.profiles where id = me;

  if p_reward = 'bronze' then
    select id into v_listing from public.listings
     where seller_id = me and status = 'active' order by created_at desc limit 1;
    if v_listing is not null then
      update public.listings
         set featured_until = greatest(coalesce(featured_until, now()), now()) + interval '3 days'
       where id = v_listing;
      msg := 'آخر إعلان ليك بقى مميز ويظهر فوق لمدة 3 أيام ⭐';
    else
      msg := 'أول ما تنزّل إعلان، فريقنا هيخليه مميز 3 أيام ⭐';
    end if;
  else
    v_until := private.grant_store(me, case p_reward when 'gold' then 90 when 'partner' then null else 30 end);
    msg := 'متجرك الموثّق اتفعّل ✅' || case when v_until is null then ' — ودايم مجاناً'
             else ' لحد ' || to_char(v_until at time zone 'Africa/Cairo', 'DD/MM/YYYY') end
        || E'\n' || 'دلوقتي عندك علامة التوثيق وصفحة متجر باسمك، وإعلاناتك بتظهر بثقة أكبر.';
  end if;

  perform private.auto_message(me, 'reward_' || p_reward,
    'مبروك يا ' || v_name || ' 🎉' || E'\n\n' || 'مكافأة ' || label || ' اتفعّلت:' || E'\n' || msg
    || E'\n\n' || 'شكراً إنك معانا، وكمّل تجمع نقط للمكافأة اللي بعدها 🎁' || E'\n' || 'فريق قطعتك');

  insert into public.support_messages (user_id, from_app, sent_by, body)
    values (me, false, me, '🎁 مكافأة اتفعّلت تلقائي: ' || label || E'\n' || 'نقطي: ' || (pts->>'points'))
    returning id into mid;
  perform private.call_notify(jsonb_build_object('type', 'support_to_admin', 'message_id', mid));
end; $$;

revoke all on function public.claim_reward(text) from public, anon;
grant execute on function public.claim_reward(text) to authenticated;
revoke all on function private.grant_store(uuid, int) from public, anon, authenticated;

select json_build_object('ok', true, 'claims_7d', (select count(*) from public.reward_claims where created_at > now() - interval '7 days'),
  'claims', (select json_agg(json_build_object('u', p.name, 'r', c.reward, 'at', c.created_at, 'store', p.is_store, 'until', p.store_until))
             from public.reward_claims c join public.profiles p on p.id = c.user_id where c.created_at > now() - interval '14 days'));
