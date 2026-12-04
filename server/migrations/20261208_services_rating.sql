-- DRAFT (not applied). 1) eight more services: cp carpentry, sw drain unclogging, cn construction/demolition workers, rb rubble removal,
-- ac AC installation, bs blacksmith, tl ceramic tiling, ot other. They are allowed in techs.ks and svc.ks/t (existing keys el,wt,net,cl,mv,pt stay).
-- 2) sv_rate(sid, stars 1-5, note): only the requester of a DONE request that had a technician, once; stores rt/rc on the request and adds to the
--    technician's public rating (techs.data.rt = {n, s}); a customer can never write these fields directly (svc_guard keeps only st).
do $m$
declare def text; old1 text := '(''el'',''wt'',''net'',''cl'',''mv'',''pt'')'; new1 text := '(''el'',''wt'',''net'',''cl'',''mv'',''pt'',''cp'',''sw'',''cn'',''rb'',''ac'',''bs'',''tl'',''ot'')';
begin
  foreach def in array array[pg_get_functiondef('public.techs_clean(jsonb)'::regprocedure), pg_get_functiondef('public.svc_guard()'::regprocedure)] loop
    if position(old1 in def) > 0 and position('''cp''' in def) = 0 then
      execute replace(def, old1, new1);
    end if;
  end loop;
end $m$;

create or replace function public.sv_rate(p_sid text, p_stars int, p_note text default '') returns boolean
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); tech text; n int; ts bigint := (extract(epoch from now())*1000)::bigint;
begin
  if me is null or p_stars is null or p_stars not between 1 and 5 then return false; end if;
  perform set_config('ejari.rpc', '1', true);
  update public.svc set data = data || jsonb_build_object('rt', p_stars, 'rc', left(coalesce(p_note, ''), 300), 'rts', ts)
    where id = p_sid and data->>'u' = me and data->>'st' = 'done' and coalesce(data->>'tech', '') <> '' and not (data ? 'rt')
    returning data->>'tech' into tech;
  get diagnostics n = row_count;
  if n = 0 then perform set_config('ejari.rpc', '', true); return false; end if;
  update public.techs set data = jsonb_set(data, '{rt}', jsonb_build_object('n', coalesce((data->'rt'->>'n')::int, 0) + 1, 's', coalesce((data->'rt'->>'s')::int, 0) + p_stars)) where id = tech;
  perform set_config('ejari.rpc', '', true);
  return true;
end $f$;
revoke execute on function public.sv_rate(text, int, text) from public, anon;
grant execute on function public.sv_rate(text, int, text) to authenticated;
