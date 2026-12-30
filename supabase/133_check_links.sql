-- 133: show what is still flagged as an outside link after the clean-up (read only).
select json_agg(json_build_object('id', id, 'status', status, 'title', title, 'description', left(description, 400)))
  from public.listings
 where private.has_outside_link(title) or private.has_outside_link(description);
