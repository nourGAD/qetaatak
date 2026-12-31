-- 136: Job applications sent from CV Match ("Apply with CV Match") to a hiring post on Qetaatak.
-- Rows are written only by the CV Match server (service role). The ad owner reads, marks seen and deletes them.
-- The CV PDF is in the private bucket job-cvs at <listing_id>/<file>.pdf; only the ad owner can open it.

create table if not exists public.job_applications (
  id          bigserial primary key,
  listing_id  bigint not null references public.listings(id) on delete cascade,
  device      text not null,                       -- anonymous CV Match install id: one application per ad per phone
  name        text not null check (char_length(name) between 2 and 80),
  title       text check (char_length(title) <= 120),
  phone       text check (char_length(phone) <= 30),
  email       text check (char_length(email) <= 120),
  location    text check (char_length(location) <= 80),
  score       int check (score between 0 and 100),
  years       numeric(4,1),
  skills      text[] not null default '{}',
  message     text check (char_length(message) <= 6000),   -- cover letter
  cv_path     text not null,
  lang        text,
  seen_at     timestamptz,
  created_at  timestamptz not null default now(),
  unique (listing_id, device)
);
create index if not exists job_applications_listing_idx on public.job_applications (listing_id, created_at desc);

alter table public.job_applications enable row level security;

drop policy if exists "ad owner reads applications" on public.job_applications;
create policy "ad owner reads applications" on public.job_applications for select to authenticated
  using (exists (select 1 from public.listings l where l.id = listing_id and l.seller_id = auth.uid()));
drop policy if exists "ad owner marks applications" on public.job_applications;
create policy "ad owner marks applications" on public.job_applications for update to authenticated
  using (exists (select 1 from public.listings l where l.id = listing_id and l.seller_id = auth.uid()))
  with check (exists (select 1 from public.listings l where l.id = listing_id and l.seller_id = auth.uid()));
drop policy if exists "ad owner deletes applications" on public.job_applications;
create policy "ad owner deletes applications" on public.job_applications for delete to authenticated
  using (exists (select 1 from public.listings l where l.id = listing_id and l.seller_id = auth.uid()));

revoke all on public.job_applications from anon, authenticated;
grant select, delete on public.job_applications to authenticated;
grant update (seen_at) on public.job_applications to authenticated;

-- Count per ad for the owner (shown on the ad as "Applicants (N)")
create or replace function public.job_applications_count(p_listing bigint)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object('total', count(*), 'new', count(*) filter (where a.seen_at is null))
    from public.job_applications a
    join public.listings l on l.id = a.listing_id
   where a.listing_id = p_listing and l.seller_id = auth.uid();
$$;
revoke all on function public.job_applications_count(bigint) from public, anon;
grant execute on function public.job_applications_count(bigint) to authenticated;

-- Private bucket for the CVs (PDF only, 3 MB)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('job-cvs', 'job-cvs', false, 3145728, array['application/pdf'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "job cvs read by ad owner" on storage.objects;
create policy "job cvs read by ad owner" on storage.objects for select to authenticated
  using (bucket_id = 'job-cvs' and exists (
    select 1 from public.listings l where l.id::text = (storage.foldername(name))[1] and l.seller_id = auth.uid()));
drop policy if exists "job cvs deleted by ad owner" on storage.objects;
create policy "job cvs deleted by ad owner" on storage.objects for delete to authenticated
  using (bucket_id = 'job-cvs' and exists (
    select 1 from public.listings l where l.id::text = (storage.foldername(name))[1] and l.seller_id = auth.uid()));

-- Tell the ad owner (bell + push). Only for a new application, not when the same person re-sends.
create or replace function private.on_job_application()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform private.call_notify(jsonb_build_object('type', 'job_application', 'listing_id', new.listing_id,
                                                 'name', new.name, 'score', new.score));
  return new;
exception when others then return new;
end; $$;
drop trigger if exists job_applications_notify on public.job_applications;
create trigger job_applications_notify after insert on public.job_applications
  for each row execute function private.on_job_application();
