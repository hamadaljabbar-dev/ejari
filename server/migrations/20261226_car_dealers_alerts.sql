-- 2026-12-26 DRAFT (NOT APPLIED, awaiting approval): car dealers section ("معارض السيارات") + "نبهني" car alerts.
-- Security model as the rest: RLS on, NO policies, clients only call the RPCs below.
--  * car_dealers: staff-granted (a user can never make themselves a dealer). A dealer may keep more active ads (default 50 instead of 3),
--    its ads carry data.dl = dealer name (badge + filter in the app).
--  * cars_add is re-created from the LIVE definition with only two changes (dealer limit + dl stamp); cars_list gets one optional filter param p_dl.
--  * car_alerts: up to 5 per user, 60 days. AFTER INSERT trigger on cars writes one 'ca' notification per matching alert (push goes through the
--    existing push_notifs trigger, same path as saved-search 'ss'). Saving an alert also returns the cars that already match (instant suggestions).

-- ---------- dealers ----------
create table if not exists public.car_dealers (
  phone text primary key, name text not null check (length(name) between 2 and 40),
  lim   int  not null default 50 check (lim between 1 and 500),
  act   boolean not null default true,
  ts    bigint not null default (extract(epoch from now())*1000)::bigint
);
alter table public.car_dealers enable row level security;

create or replace function public.dealer_set(p_phone text, p_name text, p_act boolean default true, p_lim int default 50) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
begin
  if not public.is_staff() then return jsonb_build_object('err','auth'); end if;
  if p_phone is null or p_phone !~ '^0[0-9]{10}$' or length(btrim(coalesce(p_name,''))) < 2 then return jsonb_build_object('err','bad'); end if;
  insert into public.car_dealers(phone, name, lim, act) values (p_phone, left(btrim(p_name),40), least(500,greatest(1,coalesce(p_lim,50))), coalesce(p_act,true))
    on conflict (phone) do update set name = excluded.name, lim = excluded.lim, act = excluded.act;
  return jsonb_build_object('ok',1);
end $f$;
grant execute on function public.dealer_set(text,text,boolean,int) to authenticated;

create or replace function public.dealers_list() returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
begin
  if not public.is_staff() then return jsonb_build_object('err','auth'); end if;
  return jsonb_build_object('ok',1,'rows',coalesce((select jsonb_agg(to_jsonb(x)) from (
    select d.phone, d.name, d.lim, d.act, (select count(*) from public.cars c where c.data->>'u' = d.phone and c.data->>'st' = 'a') as n
    from public.car_dealers d order by d.ts desc limit 200) x),'[]'::jsonb));
end $f$;
grant execute on function public.dealers_list() to authenticated;

-- my dealer status (to show the dealer badge / higher limit in the car form)
create or replace function public.dealer_me() returns jsonb language sql stable security definer set search_path to 'public' as $f$
  select coalesce((select jsonb_build_object('ok',1,'name',name,'lim',lim) from public.car_dealers where phone = public.my_phone() and act), jsonb_build_object('ok',0))
$f$;
grant execute on function public.dealer_me() to authenticated;

-- ---------- cars_add: live definition + dealer limit + dl stamp ----------
create or replace function public.cars_add(p jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); id text := gen_random_uuid()::text; now_ms bigint := (extract(epoch from now())*1000)::bigint;
  mk text := left(trim(coalesce(p->>'mk', '')), 30); md text := left(trim(coalesce(p->>'md', '')), 40); cl text := left(trim(coalesce(p->>'cl', '')), 20);
  g text := left(trim(coalesce(p->>'g', '')), 30); ar text := left(trim(coalesce(p->>'ar', '')), 40); d text := left(trim(coalesce(p->>'d', '')), 1500);
  fu text := coalesce(p->>'fu', 'b'); gb text := coalesce(p->>'gb', 'a'); cd text := coalesce(p->>'cd', 'f'); vd text := coalesce(p->>'vd', ''); cu text := coalesce(nullif(p->>'cu', ''), 'i');
  yr int; km int; price numeric; ph jsonb := coalesce(p->'ph', '[]'::jsonb); x text;
  re text := '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/media/[A-Za-z0-9._/-]{3,200}$';
  dl_n text; v_lim int := 3;
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err', 'auth'); end if;
  select d.name, d.lim into dl_n, v_lim from public.car_dealers d where d.phone = me and d.act;
  if dl_n is null then v_lim := 3; end if;
  if length(mk) < 2 or length(md) < 1 then return jsonb_build_object('err', 'title'); end if;
  if fu not in ('b','d','h','e') or gb not in ('a','m') or cd not in ('f','i','c') or cu not in ('i','u') then return jsonb_build_object('err', 'bad'); end if;
  begin yr := (p->>'yr')::int; km := coalesce((p->>'km')::int, 0); price := (p->>'p')::numeric; exception when others then return jsonb_build_object('err', 'bad'); end;
  if yr is null or yr < 1980 or yr > extract(year from now())::int + 1 then return jsonb_build_object('err', 'year'); end if;
  if km < 0 or km > 2000000 then return jsonb_build_object('err', 'km'); end if;
  if price is null or price < 0 or price > 100000000000 then return jsonb_build_object('err', 'price'); end if;
  if jsonb_typeof(ph) <> 'array' or jsonb_array_length(ph) < 1 or jsonb_array_length(ph) > 10 then return jsonb_build_object('err', 'photos'); end if;
  for x in select jsonb_array_elements_text(ph) loop if x !~ re then return jsonb_build_object('err', 'bad'); end if; end loop;
  if vd <> '' and vd !~ re then return jsonb_build_object('err', 'bad'); end if;
  if not public.is_staff() and (select count(*) from public.cars where data->>'u' = me and data->>'st' = 'a' and (data->>'ex')::bigint > now_ms and coalesce(data->>'hid', '0') <> '1') >= v_lim then return jsonb_build_object('err', 'limit'); end if;
  insert into public.cars(id, data) values (id, jsonb_build_object('id', id, 'u', me, 'mk', mk, 'md', md, 'yr', yr, 'km', km, 'fu', fu, 'gb', gb, 'cl', cl, 'g', g, 'ar', ar, 'p', price, 'cu', cu,
    'neg', case when (p->>'neg') = '1' then 1 else 0 end, 'cd', cd, 'd', d, 'ph', ph, 'vd', vd, 'ts', now_ms, 'ex', now_ms + 2160000000, 'st', 'a')
    || case when dl_n is not null then jsonb_build_object('dl', dl_n) else '{}'::jsonb end);
  return jsonb_build_object('ok', 1, 'id', id);
end $f$;

-- ---------- cars_list: + p_dl (1 = dealers only, 0 = individuals only, null = all) ----------
drop function if exists public.cars_list(text, text, int, int, numeric, numeric, text, int);
create or replace function public.cars_list(p_mk text default null, p_q text default null, p_y1 int default null, p_y2 int default null, p_p1 numeric default null, p_p2 numeric default null, p_fu text default null, p_off int default 0, p_dl int default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $f$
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
    order by (coalesce((data->>'bs')::bigint, 0) > now_ms) desc, (data->>'ts')::bigint desc offset greatest(coalesce(p_off, 0), 0) limit 60) m), '[]'::jsonb);
end $f$;
revoke execute on function public.cars_list(text, text, int, int, numeric, numeric, text, int, int) from public;
grant execute on function public.cars_list(text, text, int, int, numeric, numeric, text, int, int) to anon, authenticated;

-- ---------- "نبهني" car alerts ----------
create table if not exists public.car_alerts (
  id    uuid primary key default gen_random_uuid(),
  phone text not null,
  mk text, md text, y1 int, y2 int, p2 numeric, fu text, g text,
  ts bigint not null default (extract(epoch from now())*1000)::bigint,
  ex bigint not null default ((extract(epoch from now())*1000)::bigint + 60*86400000)
);
alter table public.car_alerts enable row level security;
create index if not exists car_alerts_phone on public.car_alerts(phone);

create or replace function public._car_match(a public.car_alerts, d jsonb) returns boolean language sql immutable as $f$
  select (a.mk is null or a.mk = d->>'mk') and (a.md is null or (d->>'md') ilike '%' || a.md || '%')
     and (a.y1 is null or (d->>'yr')::int >= a.y1) and (a.y2 is null or (d->>'yr')::int <= a.y2)
     and (a.p2 is null or (d->>'p')::numeric <= a.p2) and (a.fu is null or a.fu = d->>'fu') and (a.g is null or a.g = d->>'g')
$f$;
revoke all on function public._car_match(public.car_alerts, jsonb) from public, anon, authenticated;

-- cars that match one alert right now (own ads excluded), newest first, max 10
create or replace function public._car_alert_hits(a public.car_alerts) returns jsonb language sql stable security definer set search_path to 'public' as $f$
  select coalesce(jsonb_agg(c.data order by (c.data->>'ts')::bigint desc), '[]'::jsonb) from (
    select data from public.cars where (data->>'ex')::bigint > (extract(epoch from now())*1000)::bigint and coalesce(data->>'hid','0') <> '1'
      and data->>'st' = 'a' and data->>'u' <> a.phone and public._car_match(a, data) order by (data->>'ts')::bigint desc limit 10) c
$f$;
revoke all on function public._car_alert_hits(public.car_alerts) from public, anon, authenticated;

create or replace function public.car_alert_add(p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); a public.car_alerts; yr_max int := extract(year from now())::int + 1;
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err','auth'); end if;
  a.id := gen_random_uuid(); a.phone := me;
  a.mk := nullif(left(btrim(coalesce(p->>'mk','')),30),'');
  a.md := nullif(left(regexp_replace(btrim(coalesce(p->>'md','')),'[%_\\]','','g'),40),'');
  a.g  := nullif(left(btrim(coalesce(p->>'g','')),30),'');
  a.fu := nullif(p->>'fu','');
  begin a.y1 := nullif(p->>'y1','')::int; a.y2 := nullif(p->>'y2','')::int; a.p2 := nullif(p->>'p2','')::numeric;
  exception when others then return jsonb_build_object('err','bad'); end;
  if a.fu is not null and a.fu not in ('b','d','h','e') then return jsonb_build_object('err','bad'); end if;
  if (a.y1 is not null and (a.y1 < 1980 or a.y1 > yr_max)) or (a.y2 is not null and (a.y2 < 1980 or a.y2 > yr_max)) then return jsonb_build_object('err','year'); end if;
  if a.p2 is not null and (a.p2 <= 0 or a.p2 > 100000000000) then return jsonb_build_object('err','price'); end if;
  if a.mk is null and a.md is null and a.p2 is null and a.y1 is null and a.y2 is null then return jsonb_build_object('err','empty'); end if;
  delete from public.car_alerts where phone = me and ex < (extract(epoch from now())*1000)::bigint;
  if (select count(*) from public.car_alerts where phone = me) >= 5 then return jsonb_build_object('err','limit'); end if;
  a.ts := (extract(epoch from now())*1000)::bigint; a.ex := a.ts + 60*86400000;
  insert into public.car_alerts values (a.*);
  return jsonb_build_object('ok',1,'id',a.id,'hits',public._car_alert_hits(a));
end $f$;
grant execute on function public.car_alert_add(jsonb) to authenticated;

create or replace function public.car_alerts_my() returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null then return jsonb_build_object('err','auth'); end if;
  return jsonb_build_object('ok',1,'rows',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'mk',a.mk,'md',a.md,'y1',a.y1,'y2',a.y2,'p2',a.p2,'fu',a.fu,'g',a.g,'ts',a.ts,'ex',a.ex,'hits',public._car_alert_hits(a)) order by a.ts desc)
    from public.car_alerts a where a.phone = me and a.ex > (extract(epoch from now())*1000)::bigint),'[]'::jsonb));
end $f$;
grant execute on function public.car_alerts_my() to authenticated;

create or replace function public.car_alert_del(p_id uuid) returns jsonb language plpgsql security definer set search_path to 'public' as $f$
begin
  if public.my_phone() is null then return jsonb_build_object('err','auth'); end if;
  delete from public.car_alerts where id = p_id and phone = public.my_phone();
  return jsonb_build_object('ok',1);
end $f$;
grant execute on function public.car_alert_del(uuid) to authenticated;

-- a new car -> one 'ca' notification per matching alert (never to the owner). Push is sent by the existing push_notifs trigger on notifs.
create or replace function public.car_alert_tg() returns trigger language plpgsql security definer set search_path to 'public' as $f$
declare a public.car_alerts; now_ms bigint := (extract(epoch from now())*1000)::bigint; t text;
begin
  t := coalesce(new.data->>'mk','') || ' ' || coalesce(new.data->>'md','') || ' ' || coalesce(new.data->>'yr','') || ' · ' || to_char(coalesce((new.data->>'p')::numeric,0),'FM999,999,999,999,999') || ' د.ع';
  for a in select * from public.car_alerts where ex > now_ms and phone <> coalesce(new.data->>'u','') and public._car_match(car_alerts, new.data) limit 300 loop
    insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k','ca','to',a.phone,'from','support','pid',new.id,'t',left(t,80),'ts',now_ms));
  end loop;
  return null;
end $f$;
revoke all on function public.car_alert_tg() from public, anon, authenticated;
drop trigger if exists car_alert_tg on public.cars;
create trigger car_alert_tg after insert on public.cars for each row execute function public.car_alert_tg();

-- ---------- Rollback ----------
-- drop trigger car_alert_tg on public.cars; drop the car_alert_* / dealer_* functions and the 2 new tables; restore cars_list(8 args) from 20261218_cars.sql + bs ordering.
-- No existing data is modified. Client (separate step, after this applies): dealer admin UI, "معارض" filter + badge, "نبهني" form/list, 'ca' notification row.
