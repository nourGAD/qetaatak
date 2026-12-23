-- Call log in chat, friends (follow back), posts as "قطعتك", followers hear about new posts, app facts for the guide.
-- Safe to rerun.

-- 0) When the audio actually connected (for the call log and to see which calls fail).
alter table public.calls add column if not exists connected_at timestamptz;
create or replace function public.call_connected(p_id uuid)
returns void language sql security definer set search_path = public as $$
  update public.calls set connected_at = coalesce(connected_at, now()) where id = p_id and auth.uid() in (caller_id, callee_id);
$$;
revoke all on function public.call_connected(uuid) from public, anon;
grant execute on function public.call_connected(uuid) to authenticated;

-- 1) Every call leaves a line in the chat of both people ("voice call 2:31" / "missed call").
create or replace function private.log_call(c public.calls)
returns void language plpgsql security definer set search_path = public as $$
declare conv bigint; secs int; txt text;
begin
  select id into conv from public.conversations x
   where (x.buyer_id = c.caller_id and x.seller_id = c.callee_id) or (x.buyer_id = c.callee_id and x.seller_id = c.caller_id)
   order by (x.listing_id = c.listing_id) desc nulls last, x.last_message_at desc nulls last
   limit 1;
  if conv is null and c.listing_id is not null
     and exists (select 1 from public.listings l where l.id = c.listing_id and l.seller_id = c.callee_id) then
    insert into public.conversations (listing_id, buyer_id, seller_id)
    values (c.listing_id, c.caller_id, c.callee_id)
    on conflict do nothing
    returning id into conv;
    if conv is null then
      select id into conv from public.conversations
       where listing_id = c.listing_id and buyer_id = c.caller_id and seller_id = c.callee_id;
    end if;
  end if;
  if conv is null then return; end if;
  secs := greatest(0, extract(epoch from (coalesce(c.ended_at, now()) - coalesce(c.connected_at, c.answered_at)))::int);
  txt := case
    when c.answered_at is not null and c.connected_at is null then '📞 مكالمة — موصلتش'
    when c.answered_at is not null then '📞 مكالمة صوتية — ' || lpad((secs / 60)::text, 2, '0') || ':' || lpad((secs % 60)::text, 2, '0')
    when c.status = 'declined' then '📞 مكالمة مرفوضة'
    when c.status = 'busy' then '📞 مكالمة — الخط كان مشغول'
    else '📞 مكالمة فائتة' end;
  insert into public.messages (conversation_id, sender_id, body) values (conv, c.caller_id, txt);
end; $$;

create or replace function private.calls_logged()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status in ('ended', 'missed', 'declined', 'busy') and (tg_op = 'INSERT' or old.status is distinct from new.status) then
    perform private.log_call(new);
  end if;
  return new;
end; $$;
drop trigger if exists calls_logged on public.calls;
create trigger calls_logged after insert or update of status on public.calls
  for each row execute function private.calls_logged();

-- 2) Friends: both follow each other. "Does this person follow me?"
create or replace function public.follows_me(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.follows where follower_id = p_user and seller_id = auth.uid());
$$;
revoke all on function public.follows_me(uuid) from public, anon;
grant execute on function public.follows_me(uuid) to authenticated;

-- People I follow (ids), for the "Following" tab of the community.
create or replace function public.my_following_ids()
returns uuid[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(seller_id), '{}') from public.follows where follower_id = auth.uid();
$$;
revoke all on function public.my_following_ids() from public, anon;
grant execute on function public.my_following_ids() to authenticated;

-- 3) Posts and comments "باسم قطعتك" (admins only).
alter table public.posts add column if not exists as_brand boolean not null default false;
alter table public.post_comments add column if not exists as_brand boolean not null default false;
grant insert (section, body, images, video_url, link_url, as_brand) on public.posts to authenticated;
grant insert (post_id, body, as_brand) on public.post_comments to authenticated;

create or replace function private.brand_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.as_brand and not private.is_admin() and current_user not in ('postgres', 'service_role', 'supabase_admin') then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  return new;
end; $$;
drop trigger if exists posts_brand_guard on public.posts;
create trigger posts_brand_guard before insert on public.posts for each row execute function private.brand_guard();
drop trigger if exists post_comments_brand_guard on public.post_comments;
create trigger post_comments_brand_guard before insert on public.post_comments for each row execute function private.brand_guard();

-- The welcome post speaks for the brand.
update public.posts set as_brand = true where body like 'أهلاً بيكم في مجتمع قطعتك%';

-- 4) Followers hear about a new post (sellers' new ads already notify followers).
create or replace function private.post_to_followers()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not new.as_brand and exists (select 1 from public.follows where seller_id = new.user_id) then
    perform private.call_notify(jsonb_build_object('type', 'social', 'kind', 'new_post', 'post_id', new.id,
      'actor', new.user_id, 'text', left(new.body, 120)));
  end if;
  return new;
end; $$;
drop trigger if exists posts_followers on public.posts;
create trigger posts_followers after insert on public.posts for each row execute function private.post_to_followers();

-- 5) Live numbers for the "مزايا قطعتك" guide.
create or replace function public.app_facts()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'shops', (select count(distinct source) from public.external_products where updated_at > now() - interval '90 days'),
    'coupons', (select count(*) from public.coupons where active and (expires_at is null or expires_at > now())),
    'coupon_stores', (select count(distinct store) from public.coupons where active and (expires_at is null or expires_at > now())),
    'sections', (select count(*) from public.categories where parent_id is null),
    'subsections', (select count(*) from public.categories where parent_id is not null),
    'jobs', (select count(*) from public.external_jobs),
    'news_sources', (select count(distinct source) from public.news_items),
    'listings', (select count(*) from public.listings where status = 'active'),
    'users', (select count(*) from public.profiles));
$$;
grant execute on function public.app_facts() to anon, authenticated;

select json_build_object('brand_posts', (select count(*) from public.posts where as_brand), 'facts', public.app_facts());
