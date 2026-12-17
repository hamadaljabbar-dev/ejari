-- Delivery orders (water RO and gas), phase 1. DRAFT: not applied to production until approved.
-- dlv_orders: one row per order. Read by the customer (u), the provider (pv) and staff. Nobody writes directly: orders are created by
--   dlv_order, and moved by dlv_status / dlv_cancel / dlv_rate (all SECURITY DEFINER). Prices and names come from the provider's row,
--   never from the client; totals are computed here. Payment is on delivery.
-- data: u, pv, k ('water'|'gas'), it [{n,p,q}], sub, fee, tot, ar, note, la, lo, st ('new'|'acc'|'way'|'done'|'rej'|'cx'), ts, cid, rt.
-- Notifications reuse public.notifs: the RPCs set the transaction-local flag ejari.rpc so notifs_guard lets 'dlo' (new order, to the
--   provider) and 'dls' (status change, to the other side) through; users still cannot write them directly.
create table if not exists public.dlv_orders (id text primary key, data jsonb not null, updated_at timestamptz default now());
alter table public.dlv_orders enable row level security;
create unique index if not exists dlv_orders_cid on public.dlv_orders ((data->>'u'), (data->>'cid'));
create index if not exists dlv_orders_u on public.dlv_orders ((data->>'u'));
create index if not exists dlv_orders_pv on public.dlv_orders ((data->>'pv'));

grant select on public.dlv_orders to authenticated;
drop policy if exists dlv_orders_read on public.dlv_orders;
create policy dlv_orders_read on public.dlv_orders for select to authenticated
  using ((data->>'u') = public.my_phone() or (data->>'pv') = public.my_phone() or public.is_staff());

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
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) not between 1 and 10 then raise exception 'bad_items'; end if;
  for el in select * from jsonb_array_elements(p_items) loop
    if jsonb_typeof(el) is distinct from 'object' or coalesce(el->>'i', '') !~ '^[0-9]{1,2}$' or coalesce(el->>'q', '') !~ '^[0-9]{1,2}$' then raise exception 'bad_items'; end if;
    idx := (el->>'i')::int; q := (el->>'q')::int;
    if q not between 1 and 20 then raise exception 'bad_quantity'; end if;
    prod := (pv.data->'pr')->idx;
    if prod is null then raise exception 'bad_items'; end if;
    if not (pv.data->'ks') ? (prod->>'k') then raise exception 'kind_not_offered'; end if;
    if kind is not null and kind <> prod->>'k' then raise exception 'mixed_kinds'; end if;
    kind := prod->>'k';
    sub := sub + (prod->>'p')::bigint * q;
    items := items || jsonb_build_array(jsonb_build_object('n', prod->>'n', 'p', (prod->>'p')::int, 'q', q));
  end loop;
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
revoke all on function public.dlv_order(text, jsonb, text, text, numeric, numeric, text) from public;
grant execute on function public.dlv_order(text, jsonb, text, text, numeric, numeric, text) to authenticated;
