-- jobs_add / jobs_set / car_alert_add / wallet_stats multiply two integer literals (30*86400000, 60*86400000):
-- the product exceeds int4 and PostgreSQL raises "integer out of range", so publishing a job (and the others) fails with HTTP 400.
-- Fix: make the first factor bigint. The rest of each function is left exactly as it is (definitions are rewritten from the live ones).
do $$
declare r record; d text;
begin
  for r in
    select p.oid, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prokind = 'f' and p.proname in ('jobs_add','jobs_set','car_alert_add','wallet_stats')
  loop
    d := pg_get_functiondef(r.oid);
    d := regexp_replace(d, '\m(30|60)\*86400000', '\1::bigint*86400000', 'g');
    execute d;
  end loop;
end $$;
