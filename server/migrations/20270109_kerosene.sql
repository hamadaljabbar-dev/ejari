-- Kerosene (oil) in the delivery engine. Applied to production.
-- dlv_clean: kind 'oil'; ty = seller type (st station, tm roaming team, ps person); sch = today's roaming schedule {d, hf, ht, ar}.
-- dlv_prov_guard: changing the seller type sends an approved provider back to review (changing the schedule does not).

create or replace function public.dlv_clean(d jsonb) returns jsonb
language plpgsql immutable set search_path to 'public' as $f$
declare la numeric; lo numeric; ks jsonb; ar jsonb; pr jsonb; fee int; cap int; ty text; sch jsonb;
begin
  la := case when coalesce(d->>'la','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'la')::numeric end;
  lo := case when coalesce(d->>'lo','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'lo')::numeric end;
  if la is null or lo is null or la not between 28 and 38 or lo not between 38 and 49 then la := null; lo := null; end if;
  select coalesce(jsonb_agg(distinct k), '[]'::jsonb) into ks
    from jsonb_array_elements_text(case when jsonb_typeof(d->'ks') = 'array' then d->'ks' else '[]'::jsonb end) k
    where k in ('water','gas','groc','oil');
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
     where jsonb_typeof(e) = 'object' and e->>'k' in ('water','gas','groc','oil') and trim(coalesce(e->>'n','')) <> ''
       and coalesce(e->>'p','') ~ '^[0-9]{1,7}$' and (e->>'p')::int <= 1000000
     order by i limit cap) s;
  ty := case when d->>'ty' in ('st','tm','ps') then d->>'ty' else '' end;
  sch := null;
  if jsonb_typeof(d->'sch') = 'object' and coalesce(d->'sch'->>'d','') ~ '^20[0-9]{2}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$'
     and coalesce(d->'sch'->>'hf','') ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' and coalesce(d->'sch'->>'ht','') ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then
    sch := jsonb_build_object('d', d->'sch'->>'d', 'hf', d->'sch'->>'hf', 'ht', d->'sch'->>'ht', 'ar', (
      select coalesce(jsonb_agg(a order by a), '[]'::jsonb) from (
        select distinct left(trim(x), 40) a
          from jsonb_array_elements_text(case when jsonb_typeof(d->'sch'->'ar') = 'array' then d->'sch'->'ar' else '[]'::jsonb end) x
         where trim(x) <> '' limit 10) z));
  end if;
  fee := case when coalesce(d->>'fee','') ~ '^[0-9]{1,10}$' then least(50000, (d->>'fee')::numeric)::int else 0 end;
  return jsonb_build_object('n', left(trim(coalesce(d->>'n','')), 60), 'ks', ks, 'la', la, 'lo', lo, 'ar', ar, 'pr', pr, 'fee', fee, 'ty', ty, 'sch', sch,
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
        or (c->'ar') is distinct from (old.data->'ar') or (c->>'ty') is distinct from coalesce(old.data->>'ty', '');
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

revoke all on function public.dlv_clean(jsonb) from public, anon, authenticated;
