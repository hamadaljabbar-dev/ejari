-- Grocery (groc, "مسواك") inside the delivery engine. Not applied to production.
-- dlv_clean: kind 'groc'; products may carry img (https URL from our own media storage), ic (icon key) and off (sold out);
--   a store with 'groc' may list 60 products (water/gas providers keep 20).
-- dlv_prov_guard: editing products no longer sends an approved provider back to review (only name, kinds and areas do).
-- dlv_order: up to 30 lines for grocery (10 otherwise), and a sold-out product is refused ('item_unavailable').

create or replace function public.dlv_clean(d jsonb) returns jsonb
language plpgsql immutable set search_path to 'public' as $f$
declare la numeric; lo numeric; ks jsonb; ar jsonb; pr jsonb; fee int; cap int;
begin
  la := case when coalesce(d->>'la','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'la')::numeric end;
  lo := case when coalesce(d->>'lo','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'lo')::numeric end;
  if la is null or lo is null or la not between 28 and 38 or lo not between 38 and 49 then la := null; lo := null; end if;
  select coalesce(jsonb_agg(distinct k), '[]'::jsonb) into ks
    from jsonb_array_elements_text(case when jsonb_typeof(d->'ks') = 'array' then d->'ks' else '[]'::jsonb end) k
    where k in ('water','gas','groc');
  cap := case when ks ? 'groc' then 60 else 20 end;
  select coalesce(jsonb_agg(a order by a), '[]'::jsonb) into ar from (
    select distinct left(trim(x), 40) a
      from jsonb_array_elements_text(case when jsonb_typeof(d->'ar') = 'array' then d->'ar' else '[]'::jsonb end) x
     where trim(x) <> '' limit 40) s;
  select coalesce(jsonb_agg(jsonb_build_object('k', e->>'k', 'n', left(trim(e->>'n'), 40), 'p', (e->>'p')::int, 'u', left(trim(coalesce(e->>'u','')), 20),
      'img', case when coalesce(e->>'img','') ~ '^https://(media\.ejari\.site/|ekwbasxspwqynfelyhkr\.supabase\.co/storage/v1/object/public/media/)[A-Za-z0-9_./%-]{1,200}$' then e->>'img' else '' end,
      'ic', case when e->>'ic' in ('bread','milk','veg','meat','drink','clean','other') then e->>'ic' else '' end,
      'off', case when public.ji(e->'off') = 1 then 1 else 0 end) order by i), '[]'::jsonb) into pr from (
    select e, i from jsonb_array_elements(case when jsonb_typeof(d->'pr') = 'array' then d->'pr' else '[]'::jsonb end) with ordinality t(e, i)
     where jsonb_typeof(e) = 'object' and e->>'k' in ('water','gas','groc') and trim(coalesce(e->>'n','')) <> ''
       and coalesce(e->>'p','') ~ '^[0-9]{1,7}$' and (e->>'p')::int <= 1000000
     order by i limit cap) s;
  fee := case when coalesce(d->>'fee','') ~ '^[0-9]{1,10}$' then least(50000, (d->>'fee')::numeric)::int else 0 end;
  return jsonb_build_object('n', left(trim(coalesce(d->>'n','')), 60), 'ks', ks, 'la', la, 'lo', lo, 'ar', ar, 'pr', pr, 'fee', fee,
    'h24', case when public.ji(d->'h24') = 1 then 1 else 0 end,
    'hf', case when coalesce(d->>'hf','') ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then d->>'hf' else '' end,
    'ht', case when coalesce(d->>'ht','') ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then d->>'ht' else '' end,
    'wa', case when coalesce(d->>'wa','') ~ '^07[0-9]{9}$' then d->>'wa' else '' end,
    'on', case when public.ji(d->'on') = 1 then 1 else 0 end);
end $f$;

create or replace function public.dlv_prov_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); c jsonb; big boolean;
begin
  if public.is_service() or public.is_staff() or coalesce(current_setting('ejari.rpc', true), '') = '1' then
    if public.ji(new.data->'ok') = 1 and (jsonb_typeof(new.data->'pr') is distinct from 'array' or jsonb_array_length(new.data->'pr') = 0
       or jsonb_typeof(new.data->'ar') is distinct from 'array' or jsonb_array_length(new.data->'ar') = 0) then return null; end if;
    new.updated_at := now(); return new;
  end if;
  if me is null then return null; end if;
  if tg_op = 'INSERT' then
    if new.id is distinct from me then return null; end if;
    c := public.dlv_clean(new.data);
    new.data := c || jsonb_build_object('id', me, 'u', me, 'ok', 0, 'pd', 1, 'rj', 0, 'rr', '', 'on', 0,
                                        'rt', jsonb_build_object('n', 0, 's', 0), 'jobs', 0, 'ts', (extract(epoch from now())*1000)::bigint);
  else
    new.id := old.id;
    c := public.dlv_clean(new.data);
    big := (c->'ks') is distinct from (old.data->'ks') or (c->>'n') is distinct from (old.data->>'n')
        or (c->'ar') is distinct from (old.data->'ar');
    new.data := c || jsonb_build_object('id', old.id, 'u', old.data->>'u', 'rt', coalesce(old.data->'rt', '{"n":0,"s":0}'::jsonb),
                                        'jobs', coalesce(old.data->'jobs', '0'::jsonb), 'ts', coalesce(old.data->'ts', '0'::jsonb));
    if big or public.ji(old.data->'rj') = 1 then
      new.data := new.data || jsonb_build_object('ok', 0, 'pd', 1, 'rj', 0, 'rr', '', 'on', 0);
    else
      new.data := new.data || jsonb_build_object('ok', coalesce(old.data->'ok', '0'::jsonb), 'pd', coalesce(old.data->'pd', '0'::jsonb),
                                                 'rj', coalesce(old.data->'rj', '0'::jsonb), 'rr', coalesce(old.data->'rr', '""'::jsonb));
      if public.ji(old.data->'ok') <> 1 then new.data := new.data || jsonb_build_object('on', 0); end if;
    end if;
  end if;
  new.updated_at := now();
  return new;
end $f$;

create or replace function public.dlv_order(p_prov text, p_items jsonb, p_area text, p_note text, p_la numeric, p_lo numeric, p_cid text)
returns text language plpgsql security definer set search_path to 'public' as $f$
declare
  me text := public.my_phone(); pv public.dlv_providers%rowtype; el jsonb; prod jsonb; idx int; q int; sub bigint := 0; fee int;
  items jsonb := '[]'::jsonb; kind text; oid text; ex text; ts bigint := (extract(epoch from now()) * 1000)::bigint;
begin
  if me is null then raise exception 'login_required'; end if;
  if coalesce(p_cid, '') !~ '^[A-Za-z0-9_-]{8,40}$' then raise exception 'bad_cid'; end if;
  select id into ex from public.dlv_orders where data->>'u' = me and data->>'cid' = p_cid;
  if ex is not null then return ex; end if;
  if p_prov is not distinct from me then raise exception 'self_order'; end if;
  select * into pv from public.dlv_providers where id = p_prov for share;
  if not found or public.ji(pv.data->'ok') <> 1 then raise exception 'provider_unavailable'; end if;
  if public.ji(pv.data->'on') <> 1 then raise exception 'provider_closed'; end if;
  if coalesce(p_area, '') = '' or not (pv.data->'ar') ? p_area then raise exception 'area_not_covered'; end if;
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) not between 1 and 30 then raise exception 'bad_items'; end if;
  for el in select * from jsonb_array_elements(p_items) loop
    if jsonb_typeof(el) is distinct from 'object' or coalesce(el->>'i', '') !~ '^[0-9]{1,2}$' or coalesce(el->>'q', '') !~ '^[0-9]{1,2}$' then raise exception 'bad_items'; end if;
    idx := (el->>'i')::int; q := (el->>'q')::int;
    if q not between 1 and 20 then raise exception 'bad_quantity'; end if;
    prod := (pv.data->'pr')->idx;
    if prod is null then raise exception 'bad_items'; end if;
    if not (pv.data->'ks') ? (prod->>'k') then raise exception 'kind_not_offered'; end if;
    if kind is not null and kind <> prod->>'k' then raise exception 'mixed_kinds'; end if;
    kind := prod->>'k';
    if public.ji(prod->'off') = 1 then raise exception 'item_unavailable'; end if;
    sub := sub + (prod->>'p')::bigint * q;
    items := items || jsonb_build_array(jsonb_build_object('n', prod->>'n', 'p', (prod->>'p')::int, 'q', q));
  end loop;
  if kind is distinct from 'groc' and jsonb_array_length(p_items) > 10 then raise exception 'bad_items'; end if;
  fee := coalesce(nullif(pv.data->>'fee', '')::int, 0);
  oid := gen_random_uuid()::text;
  perform set_config('ejari.rpc', '1', true);
  begin
    insert into public.dlv_orders(id, data) values (oid, jsonb_build_object('id', oid, 'u', me, 'pv', pv.id, 'k', kind, 'it', items,
      'sub', sub, 'fee', fee, 'tot', sub + fee, 'ar', p_area, 'note', left(trim(coalesce(p_note, '')), 200),
      'la', case when p_la between 28 and 38 and p_lo between 38 and 49 then p_la end, 'lo', case when p_la between 28 and 38 and p_lo between 38 and 49 then p_lo end,
      'st', 'new', 'ts', ts, 'cid', p_cid));
  exception when unique_violation then
    perform set_config('ejari.rpc', '', true);
    select id into ex from public.dlv_orders where data->>'u' = me and data->>'cid' = p_cid;
    return ex;
  end;
  insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k', 'dlo', 'to', pv.id, 'from', 'support', 'pid', oid,
    't', (sub + fee)::text, 'ts', ts));
  perform set_config('ejari.rpc', '', true);
  return oid;
end $f$;

revoke all on function public.dlv_clean(jsonb) from public, anon, authenticated;
revoke all on function public.dlv_order(text, jsonb, text, text, numeric, numeric, text) from public;
grant execute on function public.dlv_order(text, jsonb, text, text, numeric, numeric, text) to authenticated;
revoke execute on function public.dlv_order(text, jsonb, text, text, numeric, numeric, text) from anon;
