-- "قطعتك الإخبارية": headlines (top / business / sports) for EG, SA, AE and gold prices, refreshed every 30 min. Safe to rerun.
create table if not exists public.news_items (
  id           bigserial primary key,
  country      text not null,
  topic        text not null check (topic in ('top', 'business', 'sports')),
  title        text not null,
  source       text,
  url          text not null unique,
  published_at timestamptz,
  created_at   timestamptz not null default now()
);
create index if not exists news_items_feed_idx on public.news_items (country, topic, published_at desc);
alter table public.news_items enable row level security;
drop policy if exists "news readable" on public.news_items;
create policy "news readable" on public.news_items for select using (true);
revoke all on public.news_items from anon, authenticated;
grant select on public.news_items to anon, authenticated;
grant all on public.news_items to service_role;
grant usage, select on sequence public.news_items_id_seq to service_role;

create table if not exists public.gold_prices (
  currency   text primary key,
  ounce      numeric, k24 numeric, k21 numeric, k18 numeric,
  change_pct numeric,
  updated_at timestamptz not null default now()
);
alter table public.gold_prices enable row level security;
drop policy if exists "gold readable" on public.gold_prices;
create policy "gold readable" on public.gold_prices for select using (true);
revoke all on public.gold_prices from anon, authenticated;
grant select on public.gold_prices to anon, authenticated;
grant all on public.gold_prices to service_role;

create table if not exists public.gold_history (
  taken_at  timestamptz primary key default now(),
  ounce_usd numeric not null,
  rates     jsonb
);
alter table public.gold_history enable row level security;
revoke all on public.gold_history from anon, authenticated;
grant all on public.gold_history to service_role;

create or replace function private.refresh_news()
returns void language plpgsql security definer set search_path = public as $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url    from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_secret';
  if v_url is null or v_secret is null then return; end if;
  perform net.http_post(url := v_url || '/functions/v1/global-search', body := jsonb_build_object('kind', 'news_auto'),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-notify-secret', v_secret),
    timeout_milliseconds := 120000);
end $$;
revoke all on function private.refresh_news() from public, anon, authenticated;

select cron.unschedule('news-refresh') where exists (select 1 from cron.job where jobname = 'news-refresh');
select cron.schedule('news-refresh', '*/30 * * * *', 'select private.refresh_news()');

select private.refresh_news();
select json_build_object('cron', (select count(*) from cron.job where jobname = 'news-refresh'));
