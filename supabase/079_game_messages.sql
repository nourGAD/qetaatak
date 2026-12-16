-- Skipping an automatic popup does not spend today's door.
create or replace function public.manual_gift()
returns jsonb language plpgsql security definer set search_path='' as $$
declare state jsonb:=public.door_visit(true);
begin
 return state || jsonb_build_object('allowed',state->>'stage'<>'done' and not exists(
   select 1 from private.door_gifts where user_id=auth.uid() and (granted_at at time zone 'Africa/Cairo')::date=public.gift_today()));
end $$;
revoke all on function public.manual_gift() from public,anon;
grant execute on function public.manual_gift() to authenticated;

create table if not exists public.game_reminders(
 user_id uuid primary key references public.profiles(id) on delete cascade,
 joined_at timestamptz not null default now()
);
alter table public.game_reminders enable row level security;
revoke all on public.game_reminders from public,anon,authenticated;
grant select,delete on public.game_reminders to authenticated;
grant insert(user_id) on public.game_reminders to authenticated;
grant select on public.game_reminders to service_role;
drop policy if exists my_game_reminders on public.game_reminders;
create policy my_game_reminders on public.game_reminders for all to authenticated
 using(user_id=auth.uid()) with check(user_id=auth.uid());

create table if not exists private.game_messages(
 user_id uuid references public.profiles(id) on delete cascade,
 day date, kind text not null, primary key(user_id,day)
);
alter table private.game_messages enable row level security;
revoke all on private.game_messages from public,anon,authenticated;

create or replace function private.game_message(u uuid,k text,st int)
returns void language plpgsql security definer set search_path='' as $$
declare ar boolean; subject text; msg text; nid bigint;
begin
 insert into private.game_messages values(u,public.gift_today(),k) on conflict do nothing;
 if not found then return; end if;
 select coalesce(locale,'ar')<>'en' into ar from public.profiles where id=u;
 if k='welcome' then
   subject:=case when ar then '🎁 أهلاً بيك! هدية التسجيل مستنياك' else '🎁 Your welcome gift is ready' end;
   msg:=case when ar then 'من الألعاب اختار أبواب الهدايا وافتح باب واحد عشان تكسب ١٠ نقط.' else 'Open Gift doors in Games and choose one door for 10 points.' end;
 elsif k='continue' then
   subject:=case when ar then '🔥 كمّل تحدي الـ٣٠ يوم' else '🔥 Keep your streak going' end;
   msg:=case when ar then 'وصلت لـ '||st||' يوم ورا بعض. افتح قطعتك قبل نص الليل عشان تكمّل!' else 'You reached '||st||' days. Open Qetaatak before midnight in Cairo to continue!' end;
 else
   subject:=case when ar then 'وحشتنا في قطعتك 👋' else 'We miss you 👋' end;
   msg:=case when ar then 'ابدأ من جديد النهارده. ٣٠ يوم متواصلين يكسبوك ٣٠ نقطة، ونقطك القديمة محفوظة.' else 'Start fresh today. Earn 30 points for 30 consecutive days. Your previous points are safe.' end;
 end if;
 insert into public.notifications(user_id,title,body,data,group_key)
 values(u,subject,msg,'{"type":"open","screen":"games"}'::jsonb,'door-game:'||k) returning id into nid;
 if exists(select 1 from public.game_reminders where user_id=u) then
   perform private.call_notify(jsonb_build_object('type','game_reminder','notification_id',nid));
 end if;
end $$;
revoke all on function private.game_message(uuid,text,int) from public,anon,authenticated;

create or replace function private.game_welcome()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from private.door_entry where user_id=new.user_id)
 and not exists(select 1 from private.door_days where user_id=new.user_id and day<new.day)
 and not exists(select 1 from private.door_gifts where user_id=new.user_id and stage='welcome') then
   perform private.game_message(new.user_id,'welcome',1);
 end if;
 return new;
end $$;
revoke all on function private.game_welcome() from public,anon,authenticated;
drop trigger if exists door_welcome on private.door_days;
create trigger door_welcome after insert on private.door_days for each row execute function private.game_welcome();

create or replace function private.remind_players()
returns void language plpgsql security definer set search_path='' as $$
declare r record;
begin
 if extract(hour from now() at time zone 'Africa/Cairo')<>19 then return;end if;
 for r in select s.user_id,x.streak, public.gift_today()-x.day as gap
 from public.game_reminders s cross join lateral (
 select day,streak from private.door_days where user_id=s.user_id order by day desc limit 1
 ) x where public.gift_today()-x.day in (1,3,7)
 and not exists(select 1 from private.game_messages m where m.user_id=s.user_id and m.day=public.gift_today())
 limit 100
 loop
  perform private.game_message(r.user_id,case when r.gap=1 then 'continue' else 'restart' end,r.streak);
 end loop;
end $$;
revoke all on function private.remind_players() from public,anon,authenticated;
select cron.schedule('daily-game-reminders','*/5 16,17 * * *','select private.remind_players()');
select 'game_messages_ready' as result;
