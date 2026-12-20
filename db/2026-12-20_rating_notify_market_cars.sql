-- Notify owners of market and car listings about new ratings (pid 'm:<id>' / 'c:<id>')
CREATE OR REPLACE FUNCTION public.rating_notify_tg()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
declare own text; ttl text; s int; pid text := new.data->>'pid'; tab text := 'mine';
begin
  if pid like 'm:%' then
    select data->>'u', data->>'t' into own, ttl from public.market where id = substr(pid,3);
  elsif pid like 'c:%' then
    select data->>'u', trim(coalesce(data->>'mk','') || ' ' || coalesce(data->>'md','')) into own, ttl from public.cars where id = substr(pid,3);
  else
    select data->>'owner', data->>'title' into own, ttl from public.props where data->>'id' = pid;
  end if;
  if own is null or own = coalesce(new.data->>'u', '') or own !~ '^[0-9]{11}$' then return null; end if;
  begin s := (new.data->>'s')::int; exception when others then s := null; end;
  if s is null or s < 1 or s > 5 then return null; end if;
  perform set_config('ejari.rpc', '1', true);
  insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k','rt','to',own,'from',coalesce(new.data->>'u',''),
    'pid',pid,'t',left(s || '★ · ' || coalesce(ttl,''),60),'ts',(extract(epoch from now())*1000)::bigint));
  perform set_config('ejari.rpc', '', true);
  return null;
end $function$;
