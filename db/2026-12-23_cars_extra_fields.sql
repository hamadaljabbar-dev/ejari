-- Cars: plate type (pl), paint (pn), origin (og), registration year (sn); list filters for og/pl.
-- Apply BEFORE deploying the client that sends p_og/p_pl.
create or replace function public.cars_add(p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare me text := public.my_phone(); id text := gen_random_uuid()::text; now_ms bigint := (extract(epoch from now())*1000)::bigint;
  mk text := left(trim(coalesce(p->>'mk', '')), 30); md text := left(trim(coalesce(p->>'md', '')), 40); cl text := left(trim(coalesce(p->>'cl', '')), 20);
  g text := left(trim(coalesce(p->>'g', '')), 30); ar text := left(trim(coalesce(p->>'ar', '')), 40); d text := left(trim(coalesce(p->>'d', '')), 1500);
  fu text := coalesce(p->>'fu', 'b'); gb text := coalesce(p->>'gb', 'a'); cd text := coalesce(p->>'cd', 'f'); vd text := coalesce(p->>'vd', ''); cu text := coalesce(nullif(p->>'cu', ''), 'i');
  pl text := coalesce(p->>'pl', ''); pn text := coalesce(p->>'pn', ''); og text := coalesce(p->>'og', ''); sn int;
  yr int; km int; price numeric; ph jsonb := coalesce(p->'ph', '[]'::jsonb); x text;
  re text := '^https://(media\.ejari\.site/|[a-z0-9]+\.supabase\.co/storage/v1/object/public/media/)[A-Za-z0-9._/-]{3,200}$';
  dl_n text; v_lim int := 3;
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err', 'auth'); end if;
  select d.name, d.lim into dl_n, v_lim from public.car_dealers d where d.phone = me and d.act;
  if dl_n is null then v_lim := 3; end if;
  if length(mk) < 2 or length(md) < 1 then return jsonb_build_object('err', 'title'); end if;
  if fu not in ('b','d','h','e') or gb not in ('a','m') or cd not in ('f','i','c') or cu not in ('i','u') then return jsonb_build_object('err', 'bad'); end if;
  if pl not in ('','p','t','l') or pn not in ('','n','p','f') or og not in ('','us','gc','kr','cn','eu','ia') then return jsonb_build_object('err', 'bad'); end if;
  begin yr := (p->>'yr')::int; km := coalesce((p->>'km')::int, 0); price := (p->>'p')::numeric; sn := nullif(p->>'sn', '')::int; exception when others then return jsonb_build_object('err', 'bad'); end;
  if sn is not null and (sn < 2000 or sn > 2060) then sn := null; end if;
  if yr is null or yr < 1980 or yr > extract(year from now())::int + 1 then return jsonb_build_object('err', 'year'); end if;
  if km < 0 or km > 2000000 then return jsonb_build_object('err', 'km'); end if;
  if price is null or price < 0 or price > 100000000000 then return jsonb_build_object('err', 'price'); end if;
  if jsonb_typeof(ph) <> 'array' or jsonb_array_length(ph) < 1 or jsonb_array_length(ph) > 10 then return jsonb_build_object('err', 'photos'); end if;
  for x in select jsonb_array_elements_text(ph) loop if x !~ re then return jsonb_build_object('err', 'bad'); end if; end loop;
  if vd <> '' and vd !~ re then return jsonb_build_object('err', 'bad'); end if;
  if not public.is_staff() and (select count(*) from public.cars where data->>'u' = me and data->>'st' = 'a' and (data->>'ex')::bigint > now_ms and coalesce(data->>'hid', '0') <> '1') >= v_lim then return jsonb_build_object('err', 'limit'); end if;
  insert into public.cars(id, data) values (id, jsonb_build_object('id', id, 'u', me, 'mk', mk, 'md', md, 'yr', yr, 'km', km, 'fu', fu, 'gb', gb, 'cl', cl, 'g', g, 'ar', ar, 'p', price, 'cu', cu,
    'neg', case when (p->>'neg') = '1' then 1 else 0 end, 'cd', cd, 'd', d, 'ph', ph, 'vd', vd, 'ts', now_ms, 'ex', now_ms + 864000000, 'st', 'a')
    || jsonb_strip_nulls(jsonb_build_object('pl', nullif(pl, ''), 'pn', nullif(pn, ''), 'og', nullif(og, ''), 'sn', sn))
    || case when dl_n is not null then jsonb_build_object('dl', dl_n) else '{}'::jsonb end);
  return jsonb_build_object('ok', 1, 'id', id);
end $function$;

drop function if exists public.cars_list(text, text, integer, integer, numeric, numeric, text, integer, integer);
create function public.cars_list(p_mk text default null, p_q text default null, p_y1 integer default null, p_y2 integer default null, p_p1 numeric default null, p_p2 numeric default null, p_fu text default null, p_off integer default 0, p_dl integer default null, p_og text default null, p_pl text default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare now_ms bigint := (extract(epoch from now())*1000)::bigint; q text := nullif(left(trim(coalesce(p_q, '')), 60), '');
begin
  return coalesce((select jsonb_agg(m.data order by (coalesce((m.data->>'bs')::bigint, 0) > now_ms) desc, (m.data->>'ts')::bigint desc) from (
    select data from public.cars
    where (data->>'ex')::bigint > now_ms and coalesce(data->>'hid', '0') <> '1' and not public.is_banned_phone(data->>'u')
      and (nullif(p_mk, '') is null or data->>'mk' = p_mk)
      and (q is null or (data->>'mk') || ' ' || (data->>'md') || ' ' || coalesce(data->>'d', '') ilike '%' || q || '%')
      and (p_y1 is null or (data->>'yr')::int >= p_y1) and (p_y2 is null or (data->>'yr')::int <= p_y2)
      and (p_p1 is null or (data->>'p')::numeric >= p_p1) and (p_p2 is null or (data->>'p')::numeric <= p_p2)
      and (nullif(p_fu, '') is null or data->>'fu' = p_fu)
      and (p_dl is null or (p_dl = 1) = (coalesce(data->>'dl', '') <> ''))
      and (nullif(p_og, '') is null or data->>'og' = p_og)
      and (nullif(p_pl, '') is null or data->>'pl' = p_pl)
    order by (coalesce((data->>'bs')::bigint, 0) > now_ms) desc, (data->>'ts')::bigint desc offset greatest(coalesce(p_off, 0), 0) limit 60) m), '[]'::jsonb);
end $function$;
grant execute on function public.cars_list(text, text, integer, integer, numeric, numeric, text, integer, integer, text, text) to anon, authenticated;
