-- APPLIED (migration name market). "سوق مستعمل": used-goods marketplace. Free, published directly, max 5 active per user, 30 days.
-- market:     (id text pk, data jsonb)  RLS on, NO policies (RPC only).
--   data = {id,u,t,d,p,neg,c,cd,ar,ph[],vd,ts,ex,st,hid}
--   u owner phone  t title  d description  p price (IQD)  neg negotiable 0/1  c category  cd condition n/g/r  ar area  ph photos  vd video url
--   st 'a' active / 's' sold (removed 3 days later)   hid 1 when hidden by 3 reports
-- market_rp:  one row per (item, reporter) -> 3 distinct reports hide the item
-- market_add(p jsonb) auth | market_list(cat,q,off) anon+auth | market_set(id,act) owner/staff: sold|active|renew|del | market_report(id) auth | market_sweep() cron
-- Expired items are moved to story_trash (files deleted by the story_gc edge function) and removed.
create table if not exists public.market (id text primary key, data jsonb not null, created_at timestamptz default now());
create table if not exists public.market_rp (mid text not null, who text not null, ts bigint not null, primary key (mid, who));
alter table public.market enable row level security;
alter table public.market_rp enable row level security;
create index if not exists market_u on public.market ((data->>'u'));
create index if not exists market_ts on public.market (((data->>'ts')::bigint) desc);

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
  insert into public.market(id, data) values (id, jsonb_build_object('id', id, 'u', me, 't', t, 'd', d, 'p', price, 'neg', case when (p->>'neg') = '1' then 1 else 0 end, 'c', c, 'cd', cd, 'ar', ar, 'ph', ph, 'vd', vd, 'ts', now_ms, 'ex', now_ms + 2592000000, 'st', 'a'));
  return jsonb_build_object('ok', 1, 'id', id);
end $f$;

create or replace function public.market_list(p_cat text default null, p_q text default null, p_off int default 0) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare now_ms bigint := (extract(epoch from now())*1000)::bigint; q text := nullif(left(trim(coalesce(p_q, '')), 60), '');
begin
  return coalesce((select jsonb_agg(m.data order by (m.data->>'ts')::bigint desc) from (
    select data from public.market
    where (data->>'ex')::bigint > now_ms and coalesce(data->>'hid', '0') <> '1' and not public.is_banned_phone(data->>'u')
      and (p_cat is null or p_cat = '' or data->>'c' = p_cat)
      and (q is null or data->>'t' ilike '%' || q || '%' or data->>'d' ilike '%' || q || '%')
    order by (data->>'ts')::bigint desc offset greatest(coalesce(p_off, 0), 0) limit 60) m), '[]'::jsonb);
end $f$;

create or replace function public.market_set(p_id text, p_act text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); now_ms bigint := (extract(epoch from now())*1000)::bigint; r record;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  select * into r from public.market where id = p_id and (data->>'u' = me or public.is_staff());
  if not found then return jsonb_build_object('err', 'gone'); end if;
  if p_act = 'sold' then update public.market set data = data || jsonb_build_object('st', 's', 'ex', now_ms + 259200000) where id = p_id;
  elsif p_act in ('active', 'renew') then update public.market set data = data || jsonb_build_object('st', 'a', 'ex', now_ms + 2592000000) where id = p_id;
  elsif p_act = 'del' then
    insert into public.story_trash(path, ts) select regexp_replace(x, '^.*/object/public/media/', ''), now_ms from (select jsonb_array_elements_text(r.data->'ph') x union all select nullif(r.data->>'vd', '')) z where x is not null on conflict do nothing;
    delete from public.market where id = p_id; delete from public.market_rp where mid = p_id;
  else return jsonb_build_object('err', 'bad'); end if;
  return jsonb_build_object('ok', 1);
end $f$;

create or replace function public.market_report(p_id text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); n int;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  insert into public.market_rp(mid, who, ts) select p_id, me, (extract(epoch from now())*1000)::bigint where exists (select 1 from public.market where id = p_id) on conflict do nothing;
  select count(*) into n from public.market_rp where mid = p_id;
  if n >= 3 then update public.market set data = data || '{"hid":1}'::jsonb where id = p_id; end if;
  return jsonb_build_object('ok', 1);
end $f$;

create or replace function public.market_sweep() returns void
language plpgsql security definer set search_path to 'public' as $f$
declare now_ms bigint := (extract(epoch from now())*1000)::bigint;
begin
  insert into public.story_trash(path, ts)
    select regexp_replace(x, '^.*/object/public/media/', ''), now_ms from (
      select jsonb_array_elements_text(data->'ph') x from public.market where (data->>'ex')::bigint < now_ms
      union all select nullif(data->>'vd', '') from public.market where (data->>'ex')::bigint < now_ms) z where x is not null
    on conflict do nothing;
  delete from public.market_rp where mid in (select id from public.market where (data->>'ex')::bigint < now_ms);
  delete from public.market where (data->>'ex')::bigint < now_ms;
end $f$;

revoke execute on function public.market_add(jsonb) from public, anon;
revoke execute on function public.market_list(text, text, int) from public;
revoke execute on function public.market_set(text, text) from public, anon;
revoke execute on function public.market_report(text) from public, anon;
revoke execute on function public.market_sweep() from public, anon, authenticated;
grant execute on function public.market_add(jsonb) to authenticated;
grant execute on function public.market_list(text, text, int) to anon, authenticated;
grant execute on function public.market_set(text, text) to authenticated;
grant execute on function public.market_report(text) to authenticated;

select cron.unschedule('story_gc');
select cron.schedule('story_gc', '* * * * *', $c$select public.story_sweep(); select public.market_sweep(); select net.http_post(url := 'https://ekwbasxspwqynfelyhkr.supabase.co/functions/v1/story_gc', body := '{}'::jsonb);$c$);
