-- Housing requests (wants) are active for 10 days (was 30): match alerts only for live requests.
do $$ declare src text; begin
  src := replace(pg_get_functiondef('public.wr_match_tg'::regproc), 'interval ''30 days''', 'interval ''10 days''');
  execute src;
end $$;
