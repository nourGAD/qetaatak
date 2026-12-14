-- 056: where a banner shows: the home page (as before), every inner page, or one section (and its sub-sections).
alter table public.banners add column if not exists placement text not null default 'home';
alter table public.banners add column if not exists category_id int references public.categories(id) on delete set null;
do $$ begin
  alter table public.banners add constraint banners_placement_check check (placement in ('home', 'inner', 'everywhere', 'section'));
exception when duplicate_object then null; end $$;
