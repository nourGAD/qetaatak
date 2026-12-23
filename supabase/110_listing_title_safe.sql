-- Ad titles never fail the 3–120 letters rule: tidy spaces, cut long titles, fill very short ones
-- from the description or the section name. Safe to rerun.
create or replace function private.listing_title_fix()
returns trigger language plpgsql security definer set search_path = public as $$
declare t text;
begin
  t := btrim(regexp_replace(coalesce(new.title, ''), '\s+', ' ', 'g'));
  if char_length(t) < 3 then
    t := btrim(t || ' ' || left(btrim(regexp_replace(coalesce(new.description, ''), '\s+', ' ', 'g')), 60));
  end if;
  if char_length(t) < 3 then
    t := btrim(coalesce((select name_ar from public.categories where id = new.category_id), 'إعلان') || ' ' || t);
  end if;
  if char_length(t) < 3 then t := 'إعلان ' || t; end if;
  new.title := left(t, 120);
  return new;
end; $$;
drop trigger if exists listing_title_fix on public.listings;
create trigger listing_title_fix before insert or update of title, description on public.listings
  for each row execute function private.listing_title_fix();

select json_build_object('title_check', (select pg_get_constraintdef(oid) from pg_constraint where conname = 'listings_title_check'));
