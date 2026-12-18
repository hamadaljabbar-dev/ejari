-- Delivery orders carry the customer's name, phone, optional second phone and exact GPS point. Not applied to production.
-- dlv_order: new trailing parameters p_name, p_ph, p_ph2 (default ''); for water/gas/oil the name (2-40), phone (07xxxxxxxxx) and a GPS point
--   inside Iraq are required (bad_name, bad_phone, bad_loc); the order stores cn, cp, cp2 and gps=1. Groceries are unchanged. The old 7-argument function is dropped.

drop function if exists public.dlv_order(text, jsonb, text, text, numeric, numeric, text);
create or replace function public.dlv_order(p_prov text, p_items jsonb, p_area text, p_note text, p_la numeric, p_lo numeric, p_cid text, p_name text default '', p_ph text default '', p_ph2 text default '')
returns text language plpgsql security definer set search_path to 'public' as $f$
declare
  me text := public.my_phone(); pv public.dlv_providers%rowtype; el jsonb; prod jsonb; idx int; q int; sub bigint := 0; fee int;
  items jsonb := '[]'::jsonb; kind text; nm text := left(trim(coalesce(p_name, '')), 40); ph1 text := trim(coalesce(p_ph, '')); ph2 text := trim(coalesce(p_ph2, '')); gps boolean := coalesce(p_la between 28 and 38 and p_lo between 38 and 49, false); oid text; ex text; ts bigint := (extract(epoch from now()) * 1000)::bigint;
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
  if kind is distinct from 'groc' then
    if char_length(nm) < 2 then raise exception 'bad_name'; end if;
    if ph1 !~ '^07[0-9]{9}$' or (ph2 <> '' and ph2 !~ '^07[0-9]{9}$') then raise exception 'bad_phone'; end if;
    if not gps then raise exception 'bad_loc'; end if;
  end if;
  fee := coalesce(nullif(pv.data->>'fee', '')::int, 0);
  oid := gen_random_uuid()::text;
  perform set_config('ejari.rpc', '1', true);
  begin
    insert into public.dlv_orders(id, data) values (oid, jsonb_build_object('id', oid, 'u', me, 'pv', pv.id, 'k', kind, 'it', items,
      'sub', sub, 'fee', fee, 'tot', sub + fee, 'ar', p_area, 'note', left(trim(coalesce(p_note, '')), 200),
      'la', case when p_la between 28 and 38 and p_lo between 38 and 49 then p_la end, 'lo', case when p_la between 28 and 38 and p_lo between 38 and 49 then p_lo end,
      'st', 'new', 'ts', ts, 'cid', p_cid,
      'cn', nm, 'cp', case when ph1 ~ '^07[0-9]{9}$' then ph1 else '' end, 'cp2', case when ph2 ~ '^07[0-9]{9}$' then ph2 else '' end, 'gps', case when gps then 1 else 0 end));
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

revoke all on function public.dlv_order(text, jsonb, text, text, numeric, numeric, text, text, text, text) from public;
grant execute on function public.dlv_order(text, jsonb, text, text, numeric, numeric, text, text, text, text) to authenticated;
revoke execute on function public.dlv_order(text, jsonb, text, text, numeric, numeric, text, text, text, text) from anon;
