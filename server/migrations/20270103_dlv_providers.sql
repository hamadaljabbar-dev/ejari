-- Delivery providers (water RO and gas), phase 1. DRAFT: not applied to production until approved.
-- dlv_providers (id = the provider's phone). Approved rows (ok = 1) are public so customers can browse; owners see their own row.
--   dlv_clean: validates and bounds every field a provider can send.
--   dlv_prov_guard: a provider creates only their own row; approval (ok/pd/rj/rr), rating (rt) and job counters (jobs) are server-owned.
--     Changing name, kinds, areas or products sends an approved provider back to review. "on" (accepting orders) needs approval.
--     Staff/service/RPC writes pass through, but a provider cannot be approved without products and areas.
create table if not exists public.dlv_providers (id text primary key, data jsonb not null, updated_at timestamptz default now());
alter table public.dlv_providers enable row level security;

create or replace function public.dlv_clean(d jsonb) returns jsonb
language plpgsql immutable set search_path to 'public' as $f$
declare la numeric; lo numeric; ks jsonb; ar jsonb; pr jsonb; fee int;
begin
  la := case when coalesce(d->>'la','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'la')::numeric end;
  lo := case when coalesce(d->>'lo','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'lo')::numeric end;
  if la is null or lo is null or la not between 28 and 38 or lo not between 38 and 49 then la := null; lo := null; end if;
  select coalesce(jsonb_agg(distinct k), '[]'::jsonb) into ks
    from jsonb_array_elements_text(case when jsonb_typeof(d->'ks') = 'array' then d->'ks' else '[]'::jsonb end) k
    where k in ('water','gas');
  select coalesce(jsonb_agg(a order by a), '[]'::jsonb) into ar from (
    select distinct left(trim(x), 40) a
      from jsonb_array_elements_text(case when jsonb_typeof(d->'ar') = 'array' then d->'ar' else '[]'::jsonb end) x
     where trim(x) <> '' limit 40) s;
  select coalesce(jsonb_agg(jsonb_build_object('k', e->>'k', 'n', left(trim(e->>'n'), 40), 'p', (e->>'p')::int, 'u', left(trim(coalesce(e->>'u','')), 20)) order by i), '[]'::jsonb) into pr from (
    select e, i from jsonb_array_elements(case when jsonb_typeof(d->'pr') = 'array' then d->'pr' else '[]'::jsonb end) with ordinality t(e, i)
     where jsonb_typeof(e) = 'object' and e->>'k' in ('water','gas') and trim(coalesce(e->>'n','')) <> ''
       and coalesce(e->>'p','') ~ '^[0-9]{1,7}$' and (e->>'p')::int <= 1000000
     order by i limit 20) s;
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
        or (c->'ar') is distinct from (old.data->'ar') or (c->'pr') is distinct from (old.data->'pr');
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

drop trigger if exists dlv_prov_guard on public.dlv_providers;
create trigger dlv_prov_guard before insert or update on public.dlv_providers for each row execute function public.dlv_prov_guard();

grant select on public.dlv_providers to anon;
grant select, insert, update, delete on public.dlv_providers to authenticated;
drop policy if exists dlv_prov_read on public.dlv_providers;
create policy dlv_prov_read on public.dlv_providers for select to anon, authenticated
  using (public.ji(data->'ok') = 1 or (data->>'u') = public.my_phone() or public.is_staff());
drop policy if exists dlv_prov_insert on public.dlv_providers;
create policy dlv_prov_insert on public.dlv_providers for insert to authenticated with check (public.my_phone() is not null);
drop policy if exists dlv_prov_update on public.dlv_providers;
create policy dlv_prov_update on public.dlv_providers for update to authenticated
  using ((data->>'u') = public.my_phone() or public.is_staff());
drop policy if exists dlv_prov_delete on public.dlv_providers;
create policy dlv_prov_delete on public.dlv_providers for delete to authenticated using (public.is_staff());
