-- 132: no outside links or other apps/sites in ads. Title or description with a link, a web address, a
-- social/WhatsApp link, or another marketplace's name is refused with 'ad_links' (the app says: remove the
-- links). Existing ads are cleaned (the link text removed) and their owners get a note. Safe to rerun.

-- Text that points somewhere else.
create or replace function private.has_outside_link(p text)
returns boolean language sql immutable as $$
  select coalesce(p, '') ~* (
    'https?://|www\.|'                                                          -- any link
    || '\m[a-z0-9-]{2,}\.(com|net|org|info|biz|io|co|me|app|ly|link|store|shop|online|site|xyz|eg|sa|ae|tv|page|top|club)\M|'
    || 'wa\.me|t\.me/|bit\.ly|linktr\.ee|chat\.whatsapp|'
    || '\m(olx|dubizzle|opensooq|haraj|cezma|hatla2ee|contactcars|aqarmap|propertyfinder)\M|'
    || 'دوبيزل|اوليكس|أوليكس|السوق المفتوح|سيزما|كيزما'
  );
$$;

-- Removes such text (for cleaning old ads).
create or replace function private.strip_outside_links(p text)
returns text language sql immutable as $$
  select nullif(trim(regexp_replace(regexp_replace(regexp_replace(coalesce(p, ''),
    '(https?://\S+|www\.\S+|\S*(wa\.me|t\.me|bit\.ly|linktr\.ee|chat\.whatsapp)\S*|\m[a-z0-9-]{2,}\.(com|net|org|info|biz|io|co|me|app|ly|link|store|shop|online|site|xyz|eg|sa|ae|tv|page|top|club)\M\S*)', '', 'gi'),
    '\m(olx|dubizzle|opensooq|haraj|cezma|hatla2ee|contactcars|aqarmap|propertyfinder)\M|دوبيزل|اوليكس|أوليكس|السوق المفتوح|سيزما|كيزما', '', 'gi'),
    '[ \t]{2,}', ' ', 'g')), '');
$$;

create or replace function private.listing_link_guard() returns trigger
language plpgsql as $$
begin
  if private.is_admin() or auth.uid() is null then return new; end if;
  if private.has_outside_link(new.title) or private.has_outside_link(new.description) then
    raise exception 'ad_links bad_words';  -- older apps show their "words not allowed" message
  end if;
  return new;
end $$;
drop trigger if exists listing_link_guard on public.listings;
create trigger listing_link_guard before insert or update of title, description on public.listings
  for each row execute function private.listing_link_guard();

-- Clean existing ads and tell their owners once.
do $$
declare r record;
begin
  for r in select id, seller_id, title from public.listings
            where private.has_outside_link(title) or private.has_outside_link(description) loop
    update public.listings
       set title = coalesce(private.strip_outside_links(title), title),
           description = private.strip_outside_links(description)
     where id = r.id;
    perform private.auto_message(r.seller_id, 'ad_links_fix',
      'شيلنا اللينكات وأسماء المواقع والتطبيقات التانية من إعلانك «' || r.title || '» — ممنوع روابط خارجية أو إعلانات لمواقع تانية في قطعتك. الناس تقدر تكلمك شات أو مكالمة من جوه التطبيق.');
  end loop;
end $$;

select json_build_object('still_with_links',
  (select count(*) from public.listings where private.has_outside_link(title) or private.has_outside_link(description)));
