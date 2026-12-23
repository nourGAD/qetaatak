-- "مجتمع قطعتك": posts (text, photos, a short clip or a link) in sections, likes, comments, reports. Safe to rerun.

create table if not exists public.posts (
  id            bigserial primary key,
  user_id       uuid not null references public.profiles(id) on delete cascade,
  section       text not null check (section in ('health', 'fitness', 'cars', 'food', 'tech', 'home', 'pets', 'work', 'travel', 'general')),
  body          text not null default '' check (char_length(body) <= 3000),
  images        text[] not null default '{}' check (cardinality(images) <= 4),
  video_url     text,
  link_url      text check (link_url is null or link_url ~ '^https://'),
  like_count    int not null default 0,
  comment_count int not null default 0,
  status        text not null default 'active' check (status in ('active', 'removed')),
  created_at    timestamptz not null default now(),
  check (char_length(body) > 0 or cardinality(images) > 0 or video_url is not null or link_url is not null)
);
create index if not exists posts_feed_idx on public.posts (status, created_at desc);
create index if not exists posts_section_idx on public.posts (section, status, created_at desc);
create index if not exists posts_user_idx on public.posts (user_id, created_at desc);

create table if not exists public.post_likes (
  post_id    bigint not null references public.posts(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);
create index if not exists post_likes_user_idx on public.post_likes (user_id);

create table if not exists public.post_comments (
  id         bigserial primary key,
  post_id    bigint not null references public.posts(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  body       text not null check (char_length(body) between 1 and 1000),
  status     text not null default 'active' check (status in ('active', 'removed')),
  created_at timestamptz not null default now()
);
create index if not exists post_comments_post_idx on public.post_comments (post_id, created_at);

create table if not exists public.post_reports (
  post_id    bigint not null references public.posts(id) on delete cascade,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  reason     text not null default '' check (char_length(reason) <= 300),
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

alter table public.posts enable row level security;
alter table public.post_likes enable row level security;
alter table public.post_comments enable row level security;
alter table public.post_reports enable row level security;
revoke all on public.posts, public.post_likes, public.post_comments, public.post_reports from anon, authenticated;
grant select on public.posts, public.post_comments to anon, authenticated;
grant select, insert, delete on public.post_likes to authenticated;
grant insert (section, body, images, video_url, link_url) on public.posts to authenticated;
grant insert (post_id, body) on public.post_comments to authenticated;
grant insert (post_id, reason) on public.post_reports to authenticated;
grant usage on sequence public.posts_id_seq, public.post_comments_id_seq to authenticated;
grant all on public.posts, public.post_likes, public.post_comments, public.post_reports to service_role;

drop policy if exists "posts read" on public.posts;
create policy "posts read" on public.posts for select using (status = 'active' or user_id = auth.uid() or private.is_admin());
drop policy if exists "posts insert" on public.posts;
create policy "posts insert" on public.posts for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "comments read" on public.post_comments;
create policy "comments read" on public.post_comments for select using (status = 'active' or user_id = auth.uid() or private.is_admin());
drop policy if exists "comments insert" on public.post_comments;
create policy "comments insert" on public.post_comments for insert to authenticated with check (
  user_id = auth.uid() and exists (select 1 from public.posts p where p.id = post_id and p.status = 'active'));
drop policy if exists "likes read" on public.post_likes;
create policy "likes read" on public.post_likes for select to authenticated using (user_id = auth.uid());
drop policy if exists "likes insert" on public.post_likes;
create policy "likes insert" on public.post_likes for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "likes delete" on public.post_likes;
create policy "likes delete" on public.post_likes for delete to authenticated using (user_id = auth.uid());
drop policy if exists "reports insert" on public.post_reports;
create policy "reports insert" on public.post_reports for insert to authenticated with check (user_id = auth.uid());

alter table public.posts alter column user_id set default auth.uid();
alter table public.post_comments alter column user_id set default auth.uid();
alter table public.post_reports alter column user_id set default auth.uid();

-- Limits and banned users: 10 posts a day, 60 comments an hour; only our storage for photos/clips.
create or replace function private.post_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.profiles where id = new.user_id and is_banned) then
    raise exception 'banned' using errcode = '42501';
  end if;
  if tg_table_name = 'posts' then
    if not public.take_rate('post:' || new.user_id, 10, 86400) then raise exception 'rate_limited'; end if;
    if new.video_url is not null and new.video_url !~ '/storage/v1/object/public/social-media/' then
      raise exception 'bad_media';
    end if;
    if exists (select 1 from unnest(new.images) u where u !~ '/storage/v1/object/public/social-media/') then
      raise exception 'bad_media';
    end if;
  else
    if not public.take_rate('comment:' || new.user_id, 60, 3600) then raise exception 'rate_limited'; end if;
  end if;
  return new;
end; $$;
drop trigger if exists posts_guard on public.posts;
create trigger posts_guard before insert on public.posts for each row execute function private.post_guard();
drop trigger if exists post_comments_guard on public.post_comments;
create trigger post_comments_guard before insert on public.post_comments for each row execute function private.post_guard();

-- Counters + a notification to the post's author.
create or replace function private.post_counts()
returns trigger language plpgsql security definer set search_path = public as $$
declare author uuid; actor uuid;
begin
  if tg_table_name = 'post_likes' then
    if tg_op = 'INSERT' then
      update public.posts set like_count = like_count + 1 where id = new.post_id returning user_id into author;
      actor := new.user_id;
      if author is distinct from actor then
        perform private.call_notify(jsonb_build_object('type', 'social', 'kind', 'like', 'post_id', new.post_id, 'user_id', author, 'actor', actor));
      end if;
    else
      update public.posts set like_count = greatest(like_count - 1, 0) where id = old.post_id;
    end if;
  else
    if tg_op = 'INSERT' then
      update public.posts set comment_count = comment_count + 1 where id = new.post_id returning user_id into author;
      actor := new.user_id;
      if author is distinct from actor then
        perform private.call_notify(jsonb_build_object('type', 'social', 'kind', 'comment', 'post_id', new.post_id,
          'user_id', author, 'actor', actor, 'text', left(new.body, 120)));
      end if;
    else
      update public.posts set comment_count = greatest(comment_count - 1, 0) where id = old.post_id;
    end if;
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end; $$;
drop trigger if exists post_likes_count on public.post_likes;
create trigger post_likes_count after insert or delete on public.post_likes for each row execute function private.post_counts();
drop trigger if exists post_comments_count on public.post_comments;
create trigger post_comments_count after insert or delete on public.post_comments for each row execute function private.post_counts();

-- Owner (or admin) removes a post / comment; 3 reports hide a post until an admin looks.
create or replace function public.remove_post(p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.posts set status = 'removed'
   where id = p_id and (user_id = auth.uid() or private.is_admin());
  if not found then raise exception 'not_yours' using errcode = '42501'; end if;
end; $$;
create or replace function public.remove_post_comment(p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
declare c public.post_comments;
begin
  select * into c from public.post_comments where id = p_id;
  if c.id is null or not (c.user_id = auth.uid() or private.is_admin()
       or exists (select 1 from public.posts p where p.id = c.post_id and p.user_id = auth.uid())) then
    raise exception 'not_yours' using errcode = '42501';
  end if;
  delete from public.post_comments where id = p_id;
end; $$;
revoke all on function public.remove_post(bigint), public.remove_post_comment(bigint) from public, anon;
grant execute on function public.remove_post(bigint), public.remove_post_comment(bigint) to authenticated;

create or replace function private.post_reported()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from public.post_reports where post_id = new.post_id) >= 3 then
    update public.posts set status = 'removed' where id = new.post_id;
  end if;
  return new;
end; $$;
drop trigger if exists post_reported on public.post_reports;
create trigger post_reported after insert on public.post_reports for each row execute function private.post_reported();

-- Photos (5 MB) and short clips (25 MB), under <user id>/.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('social-media', 'social-media', true, 26214400,
        array['image/jpeg', 'image/png', 'image/webp', 'video/mp4', 'video/quicktime', 'video/webm', 'video/3gpp'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists "social media upload" on storage.objects;
create policy "social media upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'social-media' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "social media delete" on storage.objects;
create policy "social media delete" on storage.objects for delete to authenticated
  using (bucket_id = 'social-media' and (storage.foldername(name))[1] = auth.uid()::text);

-- A welcome post so the feed isn't empty.
insert into public.posts (user_id, section, body)
select a.user_id, 'general',
  'أهلاً بيكم في مجتمع قطعتك 👋' || E'\n' ||
  'هنا تقدر تنزل بوستات وصور وفيديوهات قصيرة في الأقسام: صحة، رياضة ولياقة، عربيات، أكل وطبخ، تقنية وغيرهم.' || E'\n' ||
  'اعمل لايك وكومنت، واسأل وشارك تجربتك. خلّي الكلام محترم ومن غير نصب أو سبام 🙏'
from public.admins a
where not exists (select 1 from public.posts)
order by a.created_at nulls last
limit 1;

select json_build_object('posts', (select count(*) from public.posts),
                         'bucket', (select count(*) from storage.buckets where id = 'social-media'));
