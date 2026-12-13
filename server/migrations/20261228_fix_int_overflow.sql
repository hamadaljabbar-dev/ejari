-- 1) jobs_set / car_alert_add / wallet_stats multiply two integer literals (30*86400000, 60*86400000): the product exceeds int4 and
--    PostgreSQL raises "integer out of range" (HTTP 400). Fix: first factor becomes bigint; the rest of each function is rewritten from the live one.
do $$
declare r record; d text;
begin
  for r in
    select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prokind = 'f' and p.proname in ('jobs_set','car_alert_add','wallet_stats')
  loop
    d := regexp_replace(pg_get_functiondef(r.oid), '\m(30|60)\*86400000', '\1::bigint*86400000', 'g');
    execute d;
  end loop;
end $$;

-- 2) jobs_add: same fix, and it now keeps the workplace type (wt) and the workplace coordinates (la, lo) so people can get directions.
create or replace function public.jobs_add(p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); id text := gen_random_uuid()::text; now_ms bigint := (extract(epoch from now())*1000)::bigint;
  t text := left(btrim(coalesce(p->>'t','')),80); co text := left(btrim(coalesce(p->>'co','')),60); cat text := left(btrim(coalesce(p->>'cat','')),30);
  g text := left(btrim(coalesce(p->>'g','')),30); ar text := left(btrim(coalesce(p->>'ar','')),40); ty text := coalesce(nullif(p->>'ty',''),'f');
  sal text := left(btrim(coalesce(p->>'sal','')),40); d text := left(btrim(coalesce(p->>'d','')),2000); cp text := btrim(coalesce(p->>'cp',''));
  wt text := coalesce(nullif(p->>'wt',''),'other'); la numeric; lo numeric; row jsonb;
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err','auth'); end if;
  if length(t) < 3 or length(d) < 10 then return jsonb_build_object('err','title'); end if;
  if ty not in ('f','p','c') then return jsonb_build_object('err','bad'); end if;
  if wt not in ('school','clinic','company','shop','factory','other') then wt := 'other'; end if;
  if cp <> '' and cp !~ '^07[0-9]{9}$' then return jsonb_build_object('err','phone'); end if;
  if coalesce(p->>'la','') ~ '^-?[0-9]{1,3}(\.[0-9]{1,8})?$' and coalesce(p->>'lo','') ~ '^-?[0-9]{1,3}(\.[0-9]{1,8})?$' then
    la := (p->>'la')::numeric; lo := (p->>'lo')::numeric;
    if la < 29 or la > 38 or lo < 38 or lo > 49 then la := null; lo := null; end if;
  end if;
  if not public.is_staff() and (select count(*) from public.jobs where data->>'u' = me and data->>'st' = 'a' and (data->>'ex')::bigint > now_ms) >= 5 then return jsonb_build_object('err','limit'); end if;
  row := jsonb_build_object('id',id,'u',me,'t',t,'co',co,'cat',cat,'g',g,'ar',ar,'ty',ty,'wt',wt,'sal',sal,'d',d,'cp',cp,'ts',now_ms,'ex',now_ms + 30::bigint*86400000,'st','a');
  if la is not null then row := row || jsonb_build_object('la',la,'lo',lo); end if;
  insert into public.jobs(id, data) values (id, row);
  return jsonb_build_object('ok',1,'id',id);
end $f$;
grant execute on function public.jobs_add(jsonb) to authenticated;
