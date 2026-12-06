-- APPLIED (migration name cars). "سيارات": cars for sale. Free, published directly, max 3 active per user, 45 days.
-- cars:    (id text pk, data jsonb) RLS on, no policies (RPC only).  data = {id,u,mk,md,yr,km,fu,gb,cl,g,ar,p,neg,cd,d,ph[],vd,ts,ex,st,hid}
--   fu: b petrol / d diesel / h hybrid / e electric   gb: a automatic / m manual   cd: f fully checked / i imported / c damaged
-- cars_rp: one row per (car, reporter); 3 reports hide the ad.   cars_add / cars_list / cars_set / cars_report / cars_sweep (cron, files go to story_trash)
create table if not exists public.cars (id text primary key, data jsonb not null, created_at timestamptz default now());
create table if not exists public.cars_rp (cid text not null, who text not null, ts bigint not null, primary key (cid, who));
alter table public.cars enable row level security;
alter table public.cars_rp enable row level security;
create index if not exists cars_u on public.cars ((data->>'u'));
create index if not exists cars_ts on public.cars (((data->>'ts')::bigint) desc);

create or replace function public.cars_add(p jsonb) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); id text := gen_random_uuid()::text; now_ms bigint := (extract(epoch from now())*1000)::bigint;
  mk text := left(trim(coalesce(p->>'mk', '')), 30); md text := left(trim(coalesce(p->>'md', '')), 40); cl text := left(trim(coalesce(p->>'cl', '')), 20);
  g text := left(trim(coalesce(p->>'g', '')), 30); ar text := left(trim(coalesce(p->>'ar', '')), 40); d text := left(trim(coalesce(p->>'d', '')), 1500);
  fu text := coalesce(p->>'fu', 'b'); gb text := coalesce(p->>'gb', 'a'); cd text := coalesce(p->>'cd', 'f'); vd text := coalesce(p->>'vd', '');
  yr int; km int; price numeric; ph jsonb := coalesce(p->'ph', '[]'::jsonb); x text;
  re text := '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/media/[A-Za-z0-9._/-]{3,200}$';
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err', 'auth'); end if;
  if length(mk) < 2 or length(md) < 1 then return jsonb_build_object('err', 'title'); end if;
  if fu not in ('b','d','h','e') or gb not in ('a','m') or cd not in ('f','i','c') then return jsonb_build_object('err', 'bad'); end if;
  begin yr := (p->>'yr')::int; km := coalesce((p->>'km')::int, 0); price := (p->>'p')::numeric; exception when others then return jsonb_build_object('err', 'bad'); end;
  if yr is null or yr < 1980 or yr > extract(year from now())::int + 1 then return jsonb_build_object('err', 'year'); end if;
  if km < 0 or km > 2000000 then return jsonb_build_object('err', 'km'); end if;
  if price is null or price < 0 or price > 100000000000 then return jsonb_build_object('err', 'price'); end if;
  if jsonb_typeof(ph) <> 'array' or jsonb_array_length(ph) < 1 or jsonb_array_length(ph) > 10 then return jsonb_build_object('err', 'photos'); end if;
  for x in select jsonb_array_elements_text(ph) loop if x !~ re then return jsonb_build_object('err', 'bad'); end if; end loop;
  if vd <> '' and vd !~ re then return jsonb_build_object('err', 'bad'); end if;
  if not public.is_staff() and (select count(*) from public.cars where data->>'u' = me and data->>'st' = 'a' and (data->>'ex')::bigint > now_ms and coalesce(data->>'hid', '0') <> '1') >= 3 then return jsonb_build_object('err', 'limit'); end if;
  insert into public.cars(id, data) values (id, jsonb_build_object('id', id, 'u', me, 'mk', mk, 'md', md, 'yr', yr, 'km', km, 'fu', fu, 'gb', gb, 'cl', cl, 'g', g, 'ar', ar, 'p', price,
    'neg', case when (p->>'neg') = '1' then 1 else 0 end, 'cd', cd, 'd', d, 'ph', ph, 'vd', vd, 'ts', now_ms, 'ex', now_ms + 3888000000, 'st', 'a'));
  return jsonb_build_object('ok', 1, 'id', id);
end $f$;

create or replace function public.cars_list(p_mk text default null, p_q text default null, p_y1 int default null, p_y2 int default null, p_p1 numeric default null, p_p2 numeric default null, p_fu text default null, p_off int default 0) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare now_ms bigint := (extract(epoch from now())*1000)::bigint; q text := nullif(left(trim(coalesce(p_q, '')), 60), '');
begin
  return coalesce((select jsonb_agg(m.data order by (m.data->>'ts')::bigint desc) from (
    select data from public.cars
    where (data->>'ex')::bigint > now_ms and coalesce(data->>'hid', '0') <> '1' and not public.is_banned_phone(data->>'u')
      and (nullif(p_mk, '') is null or data->>'mk' = p_mk)
      and (q is null or (data->>'mk') || ' ' || (data->>'md') || ' ' || coalesce(data->>'d', '') ilike '%' || q || '%')
      and (p_y1 is null or (data->>'yr')::int >= p_y1) and (p_y2 is null or (data->>'yr')::int <= p_y2)
      and (p_p1 is null or (data->>'p')::numeric >= p_p1) and (p_p2 is null or (data->>'p')::numeric <= p_p2)
      and (nullif(p_fu, '') is null or data->>'fu' = p_fu)
    order by (data->>'ts')::bigint desc offset greatest(coalesce(p_off, 0), 0) limit 60) m), '[]'::jsonb);
end $f$;

create or replace function public.cars_set(p_id text, p_act text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); now_ms bigint := (extract(epoch from now())*1000)::bigint; r record;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  select * into r from public.cars where id = p_id and (data->>'u' = me or public.is_staff());
  if not found then return jsonb_build_object('err', 'gone'); end if;
  if p_act = 'sold' then update public.cars set data = data || jsonb_build_object('st', 's', 'ex', now_ms + 259200000) where id = p_id;
  elsif p_act in ('active', 'renew') then update public.cars set data = data || jsonb_build_object('st', 'a', 'ex', now_ms + 3888000000) where id = p_id;
  elsif p_act = 'del' then
    insert into public.story_trash(path, ts) select regexp_replace(x, '^.*/object/public/media/', ''), now_ms from (select jsonb_array_elements_text(r.data->'ph') x union all select nullif(r.data->>'vd', '')) z where x is not null on conflict do nothing;
    delete from public.cars where id = p_id; delete from public.cars_rp where cid = p_id;
  else return jsonb_build_object('err', 'bad'); end if;
  return jsonb_build_object('ok', 1);
end $f$;

create or replace function public.cars_report(p_id text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); n int;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  insert into public.cars_rp(cid, who, ts) select p_id, me, (extract(epoch from now())*1000)::bigint where exists (select 1 from public.cars where id = p_id) on conflict do nothing;
  select count(*) into n from public.cars_rp where cid = p_id;
  if n >= 3 then update public.cars set data = data || '{"hid":1}'::jsonb where id = p_id; end if;
  return jsonb_build_object('ok', 1);
end $f$;

create or replace function public.cars_sweep() returns void
language plpgsql security definer set search_path to 'public' as $f$
declare now_ms bigint := (extract(epoch from now())*1000)::bigint;
begin
  insert into public.story_trash(path, ts)
    select regexp_replace(x, '^.*/object/public/media/', ''), now_ms from (
      select jsonb_array_elements_text(data->'ph') x from public.cars where (data->>'ex')::bigint < now_ms
      union all select nullif(data->>'vd', '') from public.cars where (data->>'ex')::bigint < now_ms) z where x is not null
    on conflict do nothing;
  delete from public.cars_rp where cid in (select id from public.cars where (data->>'ex')::bigint < now_ms);
  delete from public.cars where (data->>'ex')::bigint < now_ms;
end $f$;

revoke execute on function public.cars_add(jsonb) from public, anon;
revoke execute on function public.cars_list(text, text, int, int, numeric, numeric, text, int) from public;
revoke execute on function public.cars_set(text, text) from public, anon;
revoke execute on function public.cars_report(text) from public, anon;
revoke execute on function public.cars_sweep() from public, anon, authenticated;
grant execute on function public.cars_add(jsonb) to authenticated;
grant execute on function public.cars_list(text, text, int, int, numeric, numeric, text, int) to anon, authenticated;
grant execute on function public.cars_set(text, text) to authenticated;
grant execute on function public.cars_report(text) to authenticated;

select cron.unschedule('story_gc');
select cron.schedule('story_gc', '* * * * *', $c$select public.story_sweep(); select public.market_sweep(); select public.cars_sweep(); select net.http_post(url := 'https://ekwbasxspwqynfelyhkr.supabase.co/functions/v1/story_gc', body := '{}'::jsonb);$c$);
