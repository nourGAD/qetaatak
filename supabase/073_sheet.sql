create or replace function public.sync_auto_deal_sources(p_ids text[])
returns void language sql security definer set search_path = public as $$
  update public.auto_deal_sources set configured=false where id <> 'offers_sheet' and not (id=any(p_ids));
$$;
create or replace function private.import_offers_sheet()
returns void language plpgsql security definer set search_path=public,extensions as $$
declare u text; s text;
begin
 select decrypted_secret into u from vault.decrypted_secrets where name='project_url';
 select decrypted_secret into s from vault.decrypted_secrets where name='notify_secret';
 if u is null or s is null then raise exception 'missing import configuration'; end if;
 perform net.http_post(url:=u||'/functions/v1/global-search',body:='{"kind":"sheet_auto"}'::jsonb,
 headers:=jsonb_build_object('Content-Type','application/json','x-notify-secret',s),timeout_milliseconds:=90000);
end $$;
revoke all on function private.import_offers_sheet() from public,anon,authenticated;
select cron.schedule('offers-sheet','0 * * * *',$job$
 select private.import_offers_sheet() where extract(hour from now() at time zone 'Africa/Cairo') in (3,9,15,21)
$job$);
select private.import_offers_sheet();
