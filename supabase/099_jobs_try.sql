-- Jobs: refresh a bigger first batch now. Safe to rerun.
select private.refresh_jobs(14);
select json_build_object('ok', true);
