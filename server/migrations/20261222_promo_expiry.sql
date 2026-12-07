-- 2026-12-22 APPLIED (migration promo_expiry): 25-day listing lifetime, paid renewal, promotion (boost) fields, cars currency, pre-deletion notices.
-- * ALL posts live 25 days. market/cars rows are deleted by the existing sweep; properties are hidden at day 25 and permanently deleted at day 26 (props_sweep).
-- * Renewal/promotion are paid through the swiftpay edge function (service role writes bs / rn / ex). Users can no longer renew for free
--   (market_set/cars_set 'renew' only for staff, or for everyone when settings.cfg.freeRenew is on, e.g. store builds).
-- * data.bs = boosted-until (ms). Lists order boosted first. props_guard keeps bs / rn / xn server-only.
-- * cars.cu = 'i' IQD (default) / 'u' USD.
-- * exp_notify(): hourly cron, notifies owners (notif kind 'xd') 3 days before deletion, once per expiry value (data.xn = ex it warned about).

create or replace function public.free_renew() returns boolean language sql stable security definer set search_path to 'public' as
$$ select coalesce((select (data->'cfg'->>'freeRenew') in ('1','true') from public.settings where id = 'main'), false) $$;

create or replace function public.market_add(p jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); id text := gen_random_uuid()::text; now_ms bigint := (extract(epoch from now())*1000)::bigint;
  t text := left(trim(coalesce(p->>'t', '')), 80); d text := left(trim(coalesce(p->>'d', '')), 1000); ar text := left(trim(coalesce(p->>'ar', '')), 40);
  c text := p->>'c'; cd text := coalesce(p->>'cd', 'g'); vd text := coalesce(p->>'vd', ''); price numeric; ph jsonb := coalesce(p->'ph', '[]'::jsonb); x text;
  re text := '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/media/[A-Za-z0-9._/-]{3,200}$';
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err', 'auth'); end if;
  if length(t) < 3 then return jsonb_build_object('err', 'title'); end if;
  if c is null or c not in ('furn','elec','phone','kids','tools','other') then return jsonb_build_object('err', 'cat'); end if;
  if cd not in ('n','g','r') then return jsonb_build_object('err', 'bad'); end if;
  begin price := (p->>'p')::numeric; exception when others then return jsonb_build_object('err', 'price'); end;
  if price is null or price < 0 or price > 100000000000 then return jsonb_build_object('err', 'price'); end if;
  if jsonb_typeof(ph) <> 'array' or jsonb_array_length(ph) < 1 or jsonb_array_length(ph) > 6 then return jsonb_build_object('err', 'photos'); end if;
  for x in select jsonb_array_elements_text(ph) loop if x !~ re then return jsonb_build_object('err', 'bad'); end if; end loop;
  if vd <> '' and vd !~ re then return jsonb_build_object('err', 'bad'); end if;
  if not public.is_staff() and (select count(*) from public.market where data->>'u' = me and data->>'st' = 'a' and (data->>'ex')::bigint > now_ms and coalesce(data->>'hid', '0') <> '1') >= 5 then return jsonb_build_object('err', 'limit'); end if;
  insert into public.market(id, data) values (id, jsonb_build_object('id', id, 'u', me, 't', t, 'd', d, 'p', price, 'neg', case when (p->>'neg') = '1' then 1 else 0 end, 'c', c, 'cd', cd, 'ar', ar, 'ph', ph, 'vd', vd, 'ts', now_ms, 'ex', now_ms + 2160000000, 'st', 'a'));
  return jsonb_build_object('ok', 1, 'id', id);
end $f$;

create or replace function public.cars_add(p jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); id text := gen_random_uuid()::text; now_ms bigint := (extract(epoch from now())*1000)::bigint;
  mk text := left(trim(coalesce(p->>'mk', '')), 30); md text := left(trim(coalesce(p->>'md', '')), 40); cl text := left(trim(coalesce(p->>'cl', '')), 20);
  g text := left(trim(coalesce(p->>'g', '')), 30); ar text := left(trim(coalesce(p->>'ar', '')), 40); d text := left(trim(coalesce(p->>'d', '')), 1500);
  fu text := coalesce(p->>'fu', 'b'); gb text := coalesce(p->>'gb', 'a'); cd text := coalesce(p->>'cd', 'f'); vd text := coalesce(p->>'vd', ''); cu text := coalesce(nullif(p->>'cu', ''), 'i');
  yr int; km int; price numeric; ph jsonb := coalesce(p->'ph', '[]'::jsonb); x text;
  re text := '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/media/[A-Za-z0-9._/-]{3,200}$';
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err', 'auth'); end if;
  if length(mk) < 2 or length(md) < 1 then return jsonb_build_object('err', 'title'); end if;
  if fu not in ('b','d','h','e') or gb not in ('a','m') or cd not in ('f','i','c') or cu not in ('i','u') then return jsonb_build_object('err', 'bad'); end if;
  begin yr := (p->>'yr')::int; km := coalesce((p->>'km')::int, 0); price := (p->>'p')::numeric; exception when others then return jsonb_build_object('err', 'bad'); end;
  if yr is null or yr < 1980 or yr > extract(year from now())::int + 1 then return jsonb_build_object('err', 'year'); end if;
  if km < 0 or km > 2000000 then return jsonb_build_object('err', 'km'); end if;
  if price is null or price < 0 or price > 100000000000 then return jsonb_build_object('err', 'price'); end if;
  if jsonb_typeof(ph) <> 'array' or jsonb_array_length(ph) < 1 or jsonb_array_length(ph) > 10 then return jsonb_build_object('err', 'photos'); end if;
  for x in select jsonb_array_elements_text(ph) loop if x !~ re then return jsonb_build_object('err', 'bad'); end if; end loop;
  if vd <> '' and vd !~ re then return jsonb_build_object('err', 'bad'); end if;
  if not public.is_staff() and (select count(*) from public.cars where data->>'u' = me and data->>'st' = 'a' and (data->>'ex')::bigint > now_ms and coalesce(data->>'hid', '0') <> '1') >= 3 then return jsonb_build_object('err', 'limit'); end if;
  insert into public.cars(id, data) values (id, jsonb_build_object('id', id, 'u', me, 'mk', mk, 'md', md, 'yr', yr, 'km', km, 'fu', fu, 'gb', gb, 'cl', cl, 'g', g, 'ar', ar, 'p', price, 'cu', cu,
    'neg', case when (p->>'neg') = '1' then 1 else 0 end, 'cd', cd, 'd', d, 'ph', ph, 'vd', vd, 'ts', now_ms, 'ex', now_ms + 2160000000, 'st', 'a'));
  return jsonb_build_object('ok', 1, 'id', id);
end $f$;

-- renew: staff, or everyone while cfg.freeRenew is on; 'active' (un-sell) no longer extends the lifetime
create or replace function public.market_set(p_id text, p_act text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); now_ms bigint := (extract(epoch from now())*1000)::bigint; r record;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  select * into r from public.market where id = p_id and (data->>'u' = me or public.is_staff());
  if not found then return jsonb_build_object('err', 'gone'); end if;
  if p_act = 'sold' then update public.market set data = data || jsonb_build_object('st', 's', 'ex', now_ms + 259200000) where id = p_id;
  elsif p_act = 'active' then update public.market set data = data || jsonb_build_object('st', 'a', 'ex', greatest((data->>'ex')::bigint, now_ms + 86400000)) where id = p_id;
  elsif p_act = 'renew' then
    if not (public.is_staff() or public.free_renew()) then return jsonb_build_object('err', 'pay'); end if;
    update public.market set data = data || jsonb_build_object('st', 'a', 'ex', now_ms + 2160000000) where id = p_id;
  elsif p_act = 'del' then
    insert into public.story_trash(path, ts) select regexp_replace(x, '^.*/object/public/media/', ''), now_ms from (select jsonb_array_elements_text(r.data->'ph') x union all select nullif(r.data->>'vd', '')) z where x is not null on conflict do nothing;
    delete from public.market where id = p_id; delete from public.market_rp where mid = p_id;
  else return jsonb_build_object('err', 'bad'); end if;
  return jsonb_build_object('ok', 1);
end $f$;

create or replace function public.cars_set(p_id text, p_act text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); now_ms bigint := (extract(epoch from now())*1000)::bigint; r record;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  select * into r from public.cars where id = p_id and (data->>'u' = me or public.is_staff());
  if not found then return jsonb_build_object('err', 'gone'); end if;
  if p_act = 'sold' then update public.cars set data = data || jsonb_build_object('st', 's', 'ex', now_ms + 259200000) where id = p_id;
  elsif p_act = 'active' then update public.cars set data = data || jsonb_build_object('st', 'a', 'ex', greatest((data->>'ex')::bigint, now_ms + 86400000)) where id = p_id;
  elsif p_act = 'renew' then
    if not (public.is_staff() or public.free_renew()) then return jsonb_build_object('err', 'pay'); end if;
    update public.cars set data = data || jsonb_build_object('st', 'a', 'ex', now_ms + 2160000000) where id = p_id;
  elsif p_act = 'del' then
    insert into public.story_trash(path, ts) select regexp_replace(x, '^.*/object/public/media/', ''), now_ms from (select jsonb_array_elements_text(r.data->'ph') x union all select nullif(r.data->>'vd', '')) z where x is not null on conflict do nothing;
    delete from public.cars where id = p_id; delete from public.cars_rp where cid = p_id;
  else return jsonb_build_object('err', 'bad'); end if;
  return jsonb_build_object('ok', 1);
end $f$;

-- boosted listings first
create or replace function public.market_list(p_cat text default null, p_q text default null, p_off integer default 0) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare now_ms bigint := (extract(epoch from now())*1000)::bigint; q text := nullif(left(trim(coalesce(p_q, '')), 60), '');
begin
  return coalesce((select jsonb_agg(m.data order by (coalesce((m.data->>'bs')::bigint, 0) > now_ms) desc, (m.data->>'ts')::bigint desc) from (
    select data from public.market
    where (data->>'ex')::bigint > now_ms and coalesce(data->>'hid', '0') <> '1' and not public.is_banned_phone(data->>'u')
      and (p_cat is null or p_cat = '' or data->>'c' = p_cat)
      and (q is null or data->>'t' ilike '%' || q || '%' or data->>'d' ilike '%' || q || '%')
    order by (coalesce((data->>'bs')::bigint, 0) > now_ms) desc, (data->>'ts')::bigint desc offset greatest(coalesce(p_off, 0), 0) limit 60) m), '[]'::jsonb);
end $f$;

create or replace function public.cars_list(p_mk text default null, p_q text default null, p_y1 int default null, p_y2 int default null, p_p1 numeric default null, p_p2 numeric default null, p_fu text default null, p_off int default 0) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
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
    order by (coalesce((data->>'bs')::bigint, 0) > now_ms) desc, (data->>'ts')::bigint desc offset greatest(coalesce(p_off, 0), 0) limit 60) m), '[]'::jsonb);
end $f$;


-- props_guard: bs (boost until), rn (paid renewal time) and xn (expiry notice marker) are server-only like pin/paid
create or replace function public.props_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
declare me text := public.my_phone(); orj int; opd int;
begin
  if public.is_service() or public.is_staff() then
    if tg_op = 'UPDATE' then new.owner_id := old.owner_id; end if;
    new.updated_at := now(); return new;
  end if;
  if tg_op = 'INSERT' then
    new.owner_id := auth.uid();
    new.data := (new.data - 'pin' - 'po' - 'pe' - 'tr' - 'tre' - 'paid' - 'payRef' - 'pinRef' - 'bs' - 'rn' - 'xn') || jsonb_build_object('owner', me, 'ok', 0, 'pd', 1, 'rj', 0);
    if coalesce(new.data->>'pay','') <> 'due' then new.data := new.data - 'pay'; end if;
    if coalesce(new.data->>'pt','') not in ('o','f','b') then new.data := new.data - 'pt'; end if;
  else
    new.id := old.id; new.owner_id := old.owner_id;
    orj := public.ji(old.data->'rj'); opd := public.ji(old.data->'pd');
    new.data := (new.data - 'pin' - 'po' - 'pe' - 'tr' - 'tre' - 'paid' - 'payRef' - 'pay' - 'pinRef' - 'bs' - 'rn' - 'xn') || jsonb_strip_nulls(jsonb_build_object(
      'pin', old.data->'pin', 'po', old.data->'po', 'pe', old.data->'pe', 'tr', old.data->'tr', 'tre', old.data->'tre',
      'paid', old.data->'paid', 'payRef', old.data->'payRef', 'pay', old.data->'pay', 'pinRef', old.data->'pinRef',
      'bs', old.data->'bs', 'rn', old.data->'rn', 'xn', old.data->'xn')) || jsonb_build_object(
      'owner', old.data->'owner', 'ok', coalesce(old.data->'ok','0'::jsonb),
      'rj', case when orj = 1 and new.data ? 'rj' and public.ji(new.data->'rj') = 0 then 0 else orj end,
      'pd', case when orj = 1 and public.ji(new.data->'pd') = 1 then 1 else opd end,
      'rr', case when orj = 1 and public.ji(new.data->'pd') = 1 then '""'::jsonb else coalesce(old.data->'rr','""'::jsonb) end);
    if old.data ? 'pt' and coalesce(old.data->>'pt','') in ('o','f','b') then
      new.data := new.data || jsonb_build_object('pt', old.data->'pt');
    elsif coalesce(new.data->>'pt','') not in ('o','f','b') then
      new.data := new.data - 'pt';
    end if;
  end if;
  new.updated_at := now();
  return new;
end $function$;

-- pre-deletion notice: 3 days before a listing ends, once per expiry value
create or replace function public.exp_notify() returns void
language plpgsql security definer set search_path to 'public' as $f$
declare now_ms bigint := (extract(epoch from now())*1000)::bigint; r record; ex bigint;
begin
  perform set_config('ejari.rpc', '1', true);
  for r in select id, data from public.market where data->>'st' = 'a' and (data->>'ex')::bigint between now_ms and now_ms + 259200000 and coalesce(data->>'xn', '') <> data->>'ex' loop
    insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k','xd','to',r.data->>'u','from','support','pid',r.id,'t',left(r.data->>'t',60),'ts',now_ms));
    update public.market set data = data || jsonb_build_object('xn', r.data->>'ex') where id = r.id;
  end loop;
  for r in select id, data from public.cars where data->>'st' = 'a' and (data->>'ex')::bigint between now_ms and now_ms + 259200000 and coalesce(data->>'xn', '') <> data->>'ex' loop
    insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k','xd','to',r.data->>'u','from','support','pid',r.id,'t',left(coalesce(r.data->>'mk','') || ' ' || coalesce(r.data->>'md',''),60),'ts',now_ms));
    update public.cars set data = data || jsonb_build_object('xn', r.data->>'ex') where id = r.id;
  end loop;
  -- properties: 25 days from the last paid renewal (rn) or publish time (id); ends = hidden until renewed
  for r in select id, data from public.props where public.ji(data->'ok') = 1 and public.ji(data->'pd') = 0 and (data->>'id') ~ '^[0-9]{13}$' loop
    ex := coalesce((data_rn(r.data)), (r.data->>'id')::bigint) + 2160000000;
    if ex between now_ms and now_ms + 259200000 and coalesce(r.data->>'xn', '') <> ex::text then
      insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k','xd','to',r.data->>'owner','from','support','pid',r.data->>'id','t',left(r.data->>'title',60),'ts',now_ms));
      update public.props set data = data || jsonb_build_object('xn', ex::text) where id = r.id;
    end if;
  end loop;
end $f$;
create or replace function public.data_rn(d jsonb) returns bigint language sql immutable as $$ select nullif(d->>'rn', '')::bigint $$;

revoke execute on function public.exp_notify() from public, anon, authenticated;
revoke execute on function public.free_renew() from public, anon;
grant execute on function public.free_renew() to authenticated;
select cron.schedule('exp_notify', '7 * * * *', $c$select public.exp_notify();$c$);

-- properties: hidden at day 25 (client fresh()), permanently deleted at day 26 (1-day grace to renew). Media goes to story_trash for the storage GC.
create or replace function public.props_sweep() returns void
language plpgsql security definer set search_path to 'public' as $f$
declare now_ms bigint := (extract(epoch from now())*1000)::bigint; ids text[];
begin
  select coalesce(array_agg(id), '{}') into ids from public.props
    where (data->>'id') ~ '^[0-9]{13}$' and public.ji(data->'ok') = 1
      and coalesce(public.data_rn(data), (data->>'id')::bigint) + 2246400000 < now_ms;
  if array_length(ids, 1) is null then return; end if;
  insert into public.story_trash(path, ts)
    select regexp_replace(x, '^.*/object/public/media/', ''), now_ms from (
      select jsonb_array_elements_text(case when jsonb_typeof(data->'photos') = 'array' then data->'photos' else '[]'::jsonb end) x from public.props where id = any(ids)
      union all select nullif(data->>'photo', '') from public.props where id = any(ids)
      union all select nullif(data->>'thumb', '') from public.props where id = any(ids)
      union all select nullif(data->>'vid', '') from public.props where id = any(ids)) z
    where x is not null and x like '%/object/public/media/%' on conflict do nothing;
  delete from public.props where id = any(ids);
end $f$;
revoke execute on function public.props_sweep() from public, anon, authenticated;
select cron.schedule('props_sweep', '17 * * * *', $c$select public.props_sweep();$c$);
