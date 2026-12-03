-- DRAFT (not applied to production). Technicians feature, phase 2: automatic dispatch of service requests to the nearest technicians.
-- sv_offers: one row per (request, technician) offer. Technicians read only their own; nobody writes directly (RPC only).
-- svc_dispatch_tg: AFTER INSERT on svc -> sv_dispatch(): the 3 nearest approved+available technicians who cover one of the requested
--   services and whose radius reaches the request get an offer and a 'svo' notification (push comes from the existing notifs trigger).
-- sv_accept: atomic first-come-first-served; the winner gets the full request, the customer gets 'svt'; others' offers expire.
-- sv_decline / sv_done: technician actions. Cancelling a request expires its open offers.
-- svc_guard / techs_guard: let the RPCs above through (transaction-local flag ejari.rpc), nothing else changes.
-- svc_tech_read: the assigned technician can read the whole request (only after accepting).
-- notifs_guard: lets the RPC-created notifications (svo/svt/svd) through; users still cannot write those kinds themselves.
-- push_save: accept app 'tech/'.

create or replace function public.km(la1 numeric, lo1 numeric, la2 numeric, lo2 numeric) returns numeric
language sql immutable set search_path to 'public' as $f$
  select 6371 * 2 * asin(sqrt(power(sin(radians(la2 - la1) / 2), 2) + cos(radians(la1)) * cos(radians(la2)) * power(sin(radians(lo2 - lo1) / 2), 2)))
$f$;

create table if not exists public.sv_offers (id text primary key, data jsonb not null, updated_at timestamptz default now());
alter table public.sv_offers enable row level security;
create index if not exists sv_offers_tid on public.sv_offers ((data->>'tid'));
create index if not exists sv_offers_sid on public.sv_offers ((data->>'sid'));
drop policy if exists sv_offers_read on public.sv_offers;
create policy sv_offers_read on public.sv_offers for select to authenticated using ((data->>'tid') = public.my_phone() or public.is_staff());

drop policy if exists svc_tech_read on public.svc;
create policy svc_tech_read on public.svc for select to authenticated using ((data->>'tech') = public.my_phone());

-- the RPCs set ejari.rpc=1 inside their own transaction so the row guards let their writes through
create or replace function public.svc_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
begin
  if public.is_service() or coalesce(current_setting('ejari.rpc', true), '') = '1' then return new; end if;
  if tg_op='INSERT' then
    if new.id !~ '^[A-Za-z0-9_-]{8,64}$' then return null; end if;
    if (select count(*) from public.svc where data->>'u'=public.my_phone() and data->>'st' in ('new','prog'))>=10 then return null; end if;
    new.data := jsonb_build_object('id',new.id,'u',public.my_phone(),'st','new','ts',(extract(epoch from now())*1000)::bigint,
      'ks',coalesce((select jsonb_agg(k) from jsonb_array_elements_text(coalesce(new.data->'ks','[]'::jsonb)) k where k in ('el','wt','net','cl','mv','pt')),'[]'::jsonb),
      't',case when new.data->>'t' in ('el','wt','net','cl','mv','pt') then new.data->>'t' else 'el' end,
      'addr',left(coalesce(new.data->>'addr',''),200),'note',left(coalesce(new.data->>'note',''),500),
      'ph',case when new.data->>'ph' ~ '^07[0-9]{9}$' then new.data->>'ph' else '' end,
      'la',case when (new.data->>'la') ~ '^-?[0-9]{1,3}(\.[0-9]+)?$' then new.data->'la' else null end,
      'lo',case when (new.data->>'lo') ~ '^-?[0-9]{1,3}(\.[0-9]+)?$' then new.data->'lo' else null end);
    new.data := jsonb_strip_nulls(new.data);
  elsif public.is_staff() then
    new.data := old.data || jsonb_build_object('st',case when new.data->>'st' in ('new','prog','done','cx') then new.data->>'st' else old.data->>'st' end);
  else
    new.data := old.data || jsonb_build_object('st', case when new.data->>'st'='cx' then 'cx' else old.data->>'st' end);
  end if;
  return new;
end $function$;

create or replace function public.techs_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); c jsonb; big boolean;
begin
  if public.is_service() or public.is_staff() or coalesce(current_setting('ejari.rpc', true), '') = '1' then new.updated_at := now(); return new; end if;
  if me is null then return null; end if;
  if tg_op = 'INSERT' then
    if new.id is distinct from me then return null; end if;
    c := public.techs_clean(new.data);
    new.data := c || jsonb_build_object('id', me, 'u', me, 'ok', 0, 'pd', 1, 'rj', 0, 'rr', '', 'on', 0,
                                        'rt', jsonb_build_object('n', 0, 's', 0), 'jobs', 0, 'ts', (extract(epoch from now())*1000)::bigint);
  else
    new.id := old.id;
    c := public.techs_clean(new.data);
    big := (c->'ks') is distinct from (old.data->'ks') or (c->>'doc') is distinct from (old.data->>'doc') or (c->>'n') is distinct from (old.data->>'n');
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

create or replace function public.sv_dispatch(p_sid text) returns int
language plpgsql security definer set search_path to 'public' as $f$
declare s record; la numeric; lo numeric; r record; n int := 0; ap text; ts bigint := (extract(epoch from now())*1000)::bigint; oid text;
begin
  select * into s from public.svc where id = p_sid;
  if not found or coalesce(s.data->>'st','') <> 'new' or (s.data ? 'tech') then return 0; end if;
  la := case when (s.data->>'la') ~ '^-?[0-9]+(\.[0-9]+)?$' then (s.data->>'la')::numeric end;
  lo := case when (s.data->>'lo') ~ '^-?[0-9]+(\.[0-9]+)?$' then (s.data->>'lo')::numeric end;
  if la is null or lo is null then return 0; end if;
  ap := concat_ws(' - ', nullif(split_part(coalesce(s.data->>'addr',''), ' - ', 1), ''), nullif(split_part(coalesce(s.data->>'addr',''), ' - ', 2), ''));
  perform set_config('ejari.rpc', '1', true);
  for r in
    select x.tid, x.d, x.rate from (
      select t.id as tid,
             public.km(la, lo, (t.data->>'la')::numeric, (t.data->>'lo')::numeric) as d,
             coalesce((t.data->'rt'->>'s')::numeric, 0) / greatest(coalesce((t.data->'rt'->>'n')::numeric, 0), 1) as rate,
             coalesce((t.data->>'rad')::numeric, 10) as rad
      from public.techs t
      where public.ji(t.data->'ok') = 1 and public.ji(t.data->'on') = 1
        and t.data->>'u' is distinct from s.data->>'u'
        and (t.data->>'la') ~ '^-?[0-9]+(\.[0-9]+)?$' and (t.data->>'lo') ~ '^-?[0-9]+(\.[0-9]+)?$'
        and exists (select 1 from jsonb_array_elements_text(coalesce(t.data->'ks', '[]'::jsonb)) k where coalesce(s.data->'ks', '[]'::jsonb) ? k)
    ) x
    where x.d <= x.rad
    order by x.d, x.rate desc
    limit 3
  loop
    oid := gen_random_uuid()::text;
    insert into public.sv_offers(id, data) values (oid, jsonb_build_object('id', oid, 'sid', p_sid, 'tid', r.tid, 'st', 'o', 'ts', ts,
      'ks', s.data->'ks', 'km', round(r.d, 1), 'ap', ap));
    insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k', 'svo', 'to', r.tid, 'from', 'support', 'pid', p_sid,
      't', round(r.d, 1)::text, 'ts', ts));
    n := n + 1;
  end loop;
  perform set_config('ejari.rpc', '', true);
  return n;
end $f$;

create or replace function public.svc_dispatch_tg() returns trigger
language plpgsql security definer set search_path to 'public' as $f$
begin
  perform public.sv_dispatch(new.id);
  return null;
end $f$;
drop trigger if exists svc_dispatch on public.svc;
create trigger svc_dispatch after insert on public.svc for each row execute function public.svc_dispatch_tg();

create or replace function public.svc_cancel_tg() returns trigger
language plpgsql security definer set search_path to 'public' as $f$
begin
  if new.data->>'st' = 'cx' and old.data->>'st' is distinct from 'cx' then
    update public.sv_offers set data = data || '{"st":"x"}'::jsonb where data->>'sid' = new.id and data->>'st' = 'o';
  end if;
  return null;
end $f$;
drop trigger if exists svc_cancel on public.svc;
create trigger svc_cancel after update on public.svc for each row execute function public.svc_cancel_tg();

create or replace function public.sv_accept(p_offer text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); o record; t record; s record; n int; ts bigint := (extract(epoch from now())*1000)::bigint;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  select * into t from public.techs where id = me and public.ji(data->'ok') = 1;
  if not found then return jsonb_build_object('err', 'not_tech'); end if;
  select * into o from public.sv_offers where id = p_offer and data->>'tid' = me for update;
  if not found or o.data->>'st' <> 'o' then return jsonb_build_object('err', 'gone'); end if;
  perform set_config('ejari.rpc', '1', true);
  update public.svc set data = data || jsonb_build_object('tech', me, 'tn', t.data->>'n', 'tp', me, 'acc', ts, 'st', 'prog')
    where id = o.data->>'sid' and coalesce(data->>'st', '') = 'new' and not (data ? 'tech');
  get diagnostics n = row_count;
  if n = 0 then
    update public.sv_offers set data = data || '{"st":"x"}'::jsonb where id = p_offer;
    perform set_config('ejari.rpc', '', true);
    return jsonb_build_object('err', 'taken');
  end if;
  update public.sv_offers set data = data || jsonb_build_object('st', case when id = p_offer then 'a' else 'x' end)
    where data->>'sid' = o.data->>'sid' and data->>'st' = 'o';
  select * into s from public.svc where id = o.data->>'sid';
  insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k', 'svt', 'to', s.data->>'u', 'from', 'support', 'pid', s.id, 't', left(coalesce(t.data->>'n', ''), 60), 'ts', ts));
  perform set_config('ejari.rpc', '', true);
  return jsonb_build_object('ok', 1, 'req', s.data);
end $f$;

create or replace function public.sv_decline(p_offer text) returns boolean
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); n int;
begin
  if me is null then return false; end if;
  update public.sv_offers set data = data || '{"st":"d"}'::jsonb where id = p_offer and data->>'tid' = me and data->>'st' = 'o';
  get diagnostics n = row_count;
  return n > 0;
end $f$;

create or replace function public.sv_done(p_sid text) returns boolean
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); n int; u text; ts bigint := (extract(epoch from now())*1000)::bigint;
begin
  if me is null then return false; end if;
  perform set_config('ejari.rpc', '1', true);
  update public.svc set data = data || jsonb_build_object('st', 'done', 'dn', ts)
    where id = p_sid and data->>'tech' = me and data->>'st' = 'prog' returning data->>'u' into u;
  get diagnostics n = row_count;
  if n = 0 then perform set_config('ejari.rpc', '', true); return false; end if;
  update public.techs set data = data || jsonb_build_object('jobs', coalesce((data->>'jobs')::int, 0) + 1) where id = me;
  insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k', 'svd', 'to', u, 'from', 'support', 'pid', p_sid, 'ts', ts));
  perform set_config('ejari.rpc', '', true);
  return true;
end $f$;

revoke execute on function public.sv_dispatch(text) from public, anon, authenticated;
revoke execute on function public.svc_dispatch_tg() from public, anon, authenticated;
revoke execute on function public.svc_cancel_tg() from public, anon, authenticated;
revoke execute on function public.svc_guard() from public, anon, authenticated;
revoke execute on function public.techs_guard() from public, anon, authenticated;
revoke execute on function public.sv_accept(text) from public, anon;
revoke execute on function public.sv_decline(text) from public, anon;
revoke execute on function public.sv_done(text) from public, anon;
grant execute on function public.sv_accept(text) to authenticated;
grant execute on function public.sv_decline(text) to authenticated;
grant execute on function public.sv_done(text) to authenticated;

create or replace function public.notifs_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
declare k text := coalesce(new.data->>'k',''); own text; me text := public.my_phone();
begin
  if public.is_service() or public.is_staff() or coalesce(current_setting('ejari.rpc', true), '') = '1' then return new; end if;
  if k not in ('v','l','m','f','ap','as','wc') then return null; end if;
  if k = 'wc' then
    select data->>'u' into own from public.wants where id = new.data->>'pid';
    if own is null then return null; end if;
    if me = own then
      if not exists(select 1 from public.dms where data->>'k' = (new.data->>'pid') || '|' || coalesce(new.data->>'to','')) then return null; end if;
    else
      new.data := new.data || jsonb_build_object('to', own);
    end if;
  end if;
  if coalesce(new.data->>'pid','') !~ '^[0-9]{0,16}$' or coalesce(new.data->>'to','') !~ '^[0-9]{11}$' then return null; end if;
  if k <> 'v' and (select count(*) from public.notifs where data->>'from'=me and data->>'k' <> 'v' and (data->>'ts')::numeric > (extract(epoch from now())-3600)*1000) >= 120 then return null; end if;
  if k='ap' and not exists(select 1 from public.apps where data->>'pid'=new.data->>'pid' and data->>'u'=me and data->>'lo'=new.data->>'to') then return null; end if;
  if k='as' and not exists(select 1 from public.apps where data->>'pid'=new.data->>'pid' and data->>'lo'=me and data->>'u'=new.data->>'to') then return null; end if;
  new.data := jsonb_build_object('k',k,'to',new.data->>'to','from',me,'pid',new.data->>'pid','ts',(extract(epoch from now())*1000)::bigint) || case when new.data ? 't' then jsonb_build_object('t',left(new.data->>'t',60)) else '{}'::jsonb end || case when new.data ? 'id' then jsonb_build_object('id',left(new.data->>'id',64)) else '{}'::jsonb end;
  return new;
end $function$;
revoke execute on function public.notifs_guard() from public, anon, authenticated;

alter publication supabase_realtime add table public.sv_offers;

create or replace function public.push_save(p_sub jsonb) returns boolean
language plpgsql security definer set search_path to 'public' as $function$
declare ph text := public.my_phone(); ep text := p_sub->>'endpoint';
begin
  if ph is null or ep is null or ep !~ '^https://' or length(ep) > 1000 or jsonb_typeof(p_sub->'keys') <> 'object' then return false; end if;
  insert into public.push_subs(id, phone, sub, ts)
  values (md5(ep), ph, jsonb_build_object('endpoint', ep, 'keys', jsonb_build_object('p256dh', p_sub->'keys'->>'p256dh', 'auth', p_sub->'keys'->>'auth'), 'app', case when p_sub->>'app' in ('admin/','cs/','tech/') then p_sub->>'app' else '' end), now())
  on conflict (id) do update set phone = excluded.phone, sub = excluded.sub, ts = now();
  return true;
end $function$;
