-- All listings expire after 10 days (was 25 for props/market/cars, 30 for jobs/lines).
do $$
declare r record; src text;
begin
  for r in select p.oid, p.proname from pg_proc p
           where p.pronamespace='public'::regnamespace
             and p.proname in ('cars_add','cars_set','market_add','market_set','exp_notify','props_sweep','jobs_add','jobs_set','ln_save')
  loop
    src := pg_get_functiondef(r.oid);
    src := replace(src, '2160000000', '864000000');
    src := replace(src, '2246400000', '864000000');
    src := replace(src, '2592000000', '864000000');
    src := replace(src, '30::bigint*86400000', '10::bigint*86400000');
    execute src;
  end loop;
end $$;

-- Existing listings: cap remaining life at 10 days from creation.
update public.market set data = data || jsonb_build_object('ex', (data->>'ts')::bigint + 864000000)
 where data->>'st'='a' and (data->>'ex')::bigint > (data->>'ts')::bigint + 864000000;
update public.cars set data = data || jsonb_build_object('ex', (data->>'ts')::bigint + 864000000)
 where data->>'st'='a' and (data->>'ex')::bigint > (data->>'ts')::bigint + 864000000;
update public.jobs set data = data || jsonb_build_object('ex', (data->>'ts')::bigint + 864000000)
 where (data->>'ex')::bigint > (data->>'ts')::bigint + 864000000;
update public.ln_posts set data = data || jsonb_build_object('ex', (data->>'ts')::bigint + 864000000)
 where (data->>'ex')::bigint > (data->>'ts')::bigint + 864000000;
