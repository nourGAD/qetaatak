-- =====================================================================
-- قطعتك — migration 012
--   Arabic-friendly search, free "bump", chat photos + read ticks,
--   price-drop alerts, app error reports, game leaderboards,
--   bad-word / duplicate checks, photo cleanup, admin broadcast.
-- Safe to run more than once.
-- =====================================================================

-- ---------- 1) Arabic-friendly search ---------------------------------
-- "ثلاجه" finds "ثلاجة", "اي" finds "أي", "مكيف" finds "مُكيّف"...
create or replace function public.ar_norm(t text)
returns text language sql immutable parallel safe as $$
  select lower(translate(
    regexp_replace(coalesce(t, ''), '[\u064B-\u065F\u0670\u0640]', '', 'g'), -- harakat + tatweel
    'أإآٱىةؤئ', 'اااايهوي'));
$$;
grant execute on function public.ar_norm(text) to anon, authenticated;

alter table public.listings drop column if exists search_text;
alter table public.listings add column search_text text
  generated always as (public.ar_norm(title || ' ' || coalesce(description, ''))) stored;
grant select (search_text) on public.listings to anon, authenticated;
create index if not exists listings_search_trgm on public.listings using gin (search_text gin_trgm_ops);

-- ---------- 2) Bump: move a listing back to the top -------------------
alter table public.listings add column if not exists bumped_at timestamptz;
update public.listings set bumped_at = created_at where bumped_at is null;
alter table public.listings alter column bumped_at set default now();
alter table public.listings alter column bumped_at set not null;
grant select (bumped_at) on public.listings to anon, authenticated;
create index if not exists listings_bumped on public.listings (status, bumped_at desc);

-- Free once every 7 days (stores: every day). Returns the next time it is allowed.
create or replace function public.bump_listing(p_listing_id bigint)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare
  l public.listings;
  store boolean;
  wait interval;
begin
  select * into l from public.listings where id = p_listing_id;
  if l.id is null or l.seller_id <> auth.uid() then raise exception 'not_yours'; end if;
  if l.status not in ('active', 'reserved') then raise exception 'not_active'; end if;
  select is_store and coalesce(store_until, now()) >= now() into store from public.profiles where id = auth.uid();
  wait := case when store then interval '1 day' else interval '7 days' end;
  if l.bumped_at > now() - wait then
    raise exception 'bump_wait:%', to_char(l.bumped_at + wait, 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
  end if;
  update public.listings set bumped_at = now() where id = p_listing_id;
  return now() + wait;
end; $$;
grant execute on function public.bump_listing(bigint) to authenticated;

-- ---------- 3) Chat: photos + "seen" ticks ----------------------------
alter table public.messages add column if not exists image_url text;
alter table public.messages add column if not exists read_at timestamptz;
grant insert (image_url) on public.messages to authenticated;

create or replace function public.mark_read(p_conversation_id bigint)
returns void language sql security definer set search_path = public as $$
  update public.messages m set read_at = now()
   where m.conversation_id = p_conversation_id and m.sender_id <> auth.uid() and m.read_at is null
     and exists (select 1 from public.conversations c where c.id = p_conversation_id
                  and auth.uid() in (c.buyer_id, c.seller_id));
$$;
grant execute on function public.mark_read(bigint) to authenticated;

-- ---------- 4) Price drop → tell people who saved the listing ----------
create or replace function private.on_price_drop()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.price < old.price and new.status = 'active' then
    perform private.call_notify(jsonb_build_object('type', 'price_drop', 'listing_id', new.id, 'old_price', old.price));
  end if;
  return new;
end; $$;
drop trigger if exists listings_price_drop on public.listings;
create trigger listings_price_drop after update of price on public.listings
  for each row execute function private.on_price_drop();

-- ---------- 5) App error reports (crashes) ----------------------------
create table if not exists public.app_errors (
  id          bigserial primary key,
  user_id     uuid,
  message     text not null,
  stack       text,
  app_version text,
  platform    text,
  created_at  timestamptz not null default now()
);
create index if not exists app_errors_recent on public.app_errors (created_at desc);
alter table public.app_errors enable row level security;
drop policy if exists "anyone reports errors" on public.app_errors;
create policy "anyone reports errors" on public.app_errors for insert with check (true);
grant insert on public.app_errors to anon, authenticated;
grant usage on sequence public.app_errors_id_seq to anon, authenticated;

create or replace function public.admin_errors()
returns table (id bigint, message text, stack text, app_version text, platform text, created_at timestamptz,
               email text, times bigint)
language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  -- Keep the table small.
  delete from public.app_errors e where e.created_at < now() - interval '30 days';
  return query
    select max(e.id), e.message, max(e.stack), max(e.app_version), max(e.platform), max(e.created_at),
           max(u.email)::text, count(*)
      from public.app_errors e left join auth.users u on u.id = e.user_id
     group by e.message
     order by max(e.created_at) desc
     limit 50;
end; $$;

-- ---------- 6) Game leaderboards --------------------------------------
create table if not exists public.game_scores (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  game       text not null check (char_length(game) <= 30),
  score      int not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, game)
);
alter table public.game_scores enable row level security;
drop policy if exists "scores readable" on public.game_scores;
create policy "scores readable" on public.game_scores for select using (true);
grant select on public.game_scores to anon, authenticated;

create or replace function public.submit_score(p_game text, p_score int, p_lower_is_better boolean default false)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or p_score < 0 or p_score > 10000000 then return; end if;
  insert into public.game_scores (user_id, game, score) values (auth.uid(), p_game, p_score)
  on conflict (user_id, game) do update
    set score = excluded.score, updated_at = now()
    where (p_lower_is_better and excluded.score < game_scores.score)
       or (not p_lower_is_better and excluded.score > game_scores.score);
end; $$;
grant execute on function public.submit_score(text, int, boolean) to authenticated;

create or replace function public.leaderboard(p_game text, p_lower_is_better boolean default false)
returns table (rank bigint, name text, score int, me boolean)
language sql stable security definer set search_path = public as $$
  select row_number() over (order by case when p_lower_is_better then s.score else -s.score end, s.updated_at),
         coalesce(nullif(p.store_name, ''), p.name, '—'), s.score, s.user_id = auth.uid()
    from public.game_scores s join public.profiles p on p.id = s.user_id
   where s.game = p_game and not p.is_banned
   order by 1
   limit 50;
$$;
grant execute on function public.leaderboard(text, boolean) to anon, authenticated;

-- ---------- 7) Bad words + duplicate listings -------------------------
create table if not exists public.blocked_words (word text primary key);
alter table public.blocked_words enable row level security;
insert into public.blocked_words (word) values
  ('سلاح'), ('مسدس'), ('حشيش'), ('ترامادول'), ('مخدرات'), ('بانجو'), ('فياجرا'), ('اترامادول'),
  ('weapon'), ('pistol'), ('hashish'), ('cocaine'), ('tramadol'), ('viagra')
on conflict do nothing;

create or replace function private.check_listing_content()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  admin boolean := coalesce((select is_admin from public.profiles where id = auth.uid()), false);
  w text;
begin
  if admin or auth.uid() is null then return new; end if;
  select b.word into w from public.blocked_words b
   where public.ar_norm(new.title || ' ' || coalesce(new.description, '')) like '%' || public.ar_norm(b.word) || '%'
   limit 1;
  if w is not null then raise exception 'bad_words'; end if;
  if tg_op = 'INSERT' and exists (
       select 1 from public.listings l
        where l.seller_id = new.seller_id and l.status in ('active', 'reserved')
          and public.ar_norm(l.title) = public.ar_norm(new.title)
          and l.created_at > now() - interval '7 days') then
    raise exception 'duplicate_listing';
  end if;
  return new;
end; $$;
drop trigger if exists listings_content_check on public.listings;
create trigger listings_content_check before insert or update of title, description on public.listings
  for each row execute function private.check_listing_content();

create or replace function public.admin_blocked_words(p_add text, p_remove text)
returns setof text language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  if coalesce(trim(p_add), '') <> '' then insert into public.blocked_words values (trim(p_add)) on conflict do nothing; end if;
  if coalesce(trim(p_remove), '') <> '' then delete from public.blocked_words where word = trim(p_remove); end if;
  return query select word from public.blocked_words order by word;
end; $$;

-- ---------- 8) Photo cleanup (photos no listing/profile/chat uses) -----
create or replace function public.orphan_photos()
returns table (name text) language sql stable security definer set search_path = public, storage as $$
  select o.name from storage.objects o
   where o.bucket_id = 'listing-images'
     and o.created_at < now() - interval '2 days'
     and not exists (select 1 from public.listing_images i where i.url like '%/' || o.name)
     and not exists (select 1 from public.profiles p where p.avatar_url like '%/' || o.name)
     and not exists (select 1 from public.messages m where m.image_url like '%/' || o.name)
   limit 500;
$$;
revoke execute on function public.orphan_photos() from public, anon, authenticated;
grant execute on function public.orphan_photos() to service_role;

do $$
begin
  perform cron.unschedule('qetaatak-photo-cleanup') where exists (select 1 from cron.job where jobname = 'qetaatak-photo-cleanup');
  perform cron.schedule('qetaatak-photo-cleanup', '30 2 * * *',
    $c$ select private.call_notify('{"type": "cleanup"}'::jsonb) $c$);
end $$;

-- Chat photos live in the same bucket under chat/<conversation>/...; participants may upload there.
drop policy if exists "chat photos upload" on storage.objects;
create policy "chat photos upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'listing-images' and (storage.foldername(name))[1] = 'chat'
              and exists (select 1 from public.conversations c
                           where c.id::text = (storage.foldername(name))[2]
                             and auth.uid() in (c.buyer_id, c.seller_id)));

-- ---------- 9) Admin: message everybody -------------------------------
create or replace function public.admin_broadcast(p_title text, p_body text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform private.assert_admin();
  if coalesce(trim(p_body), '') = '' then raise exception 'empty'; end if;
  perform private.call_notify(jsonb_build_object('type', 'broadcast', 'title', left(p_title, 80), 'body', left(p_body, 300)));
end; $$;

do $$
declare f text;
begin
  foreach f in array array['admin_errors()', 'admin_blocked_words(text, text)', 'admin_broadcast(text, text)']
  loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

select 'ok' as migration_012;
