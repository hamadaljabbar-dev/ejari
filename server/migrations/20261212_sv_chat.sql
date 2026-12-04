-- DRAFT (not applied). In-app chat between the customer and the technician who accepted a service request.
-- sv_msgs: one row per message, RLS on and NO policies (RPC only). sv_msg(sid, text) sends (participants only, request must be prog/done,
--   max 500 chars, 15 msgs/min), sv_msgs(sid, since) reads (participants + staff).
-- Notification: 'svm' to the customer / 'svmt' to the technician (throttled to one per minute per request+recipient); the push edge function
--   sends svm to the main app and svmt to the technicians app.
create table if not exists public.sv_msgs (id text primary key, data jsonb not null, created_at timestamptz default now());
alter table public.sv_msgs enable row level security;
create index if not exists sv_msgs_sid on public.sv_msgs ((data->>'sid'));

create or replace function public.sv_msg(p_sid text, p_t text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); s record; t text := left(trim(coalesce(p_t, '')), 500); other text; mid text := gen_random_uuid()::text;
  ts bigint := (extract(epoch from now())*1000)::bigint; nk text;
begin
  if me is null or t = '' then return jsonb_build_object('err', 'bad'); end if;
  select * into s from public.svc where id = p_sid;
  if not found then return jsonb_build_object('err', 'gone'); end if;
  if me is distinct from s.data->>'u' and me is distinct from s.data->>'tech' then return jsonb_build_object('err', 'auth'); end if;
  if not (s.data ? 'tech') or s.data->>'st' not in ('prog', 'done') then return jsonb_build_object('err', 'closed'); end if;
  if (select count(*) from public.sv_msgs where data->>'f' = me and (data->>'ts')::bigint > ts - 60000) >= 15 then return jsonb_build_object('err', 'rate'); end if;
  other := case when me = s.data->>'u' then s.data->>'tech' else s.data->>'u' end;
  nk := case when other = s.data->>'tech' then 'svmt' else 'svm' end;
  insert into public.sv_msgs(id, data) values (mid, jsonb_build_object('id', mid, 'sid', p_sid, 'f', me, 't', t, 'ts', ts));
  if not exists (select 1 from public.notifs where data->>'k' = nk and data->>'pid' = p_sid and data->>'to' = other and (data->>'ts')::bigint > ts - 60000) then
    perform set_config('ejari.rpc', '1', true);
    insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k', nk, 'to', other, 'from', 'support', 'pid', p_sid, 't', left(t, 60), 'ts', ts));
    perform set_config('ejari.rpc', '', true);
  end if;
  return jsonb_build_object('ok', 1, 'id', mid, 'ts', ts);
end $f$;

create or replace function public.sv_msgs(p_sid text, p_since bigint default 0) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); s record;
begin
  select * into s from public.svc where id = p_sid;
  if not found or me is null then return '[]'::jsonb; end if;
  if me is distinct from s.data->>'u' and me is distinct from s.data->>'tech' and not public.is_staff() then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.data->>'id', 'f', x.data->>'f', 't', x.data->>'t', 'ts', (x.data->>'ts')::bigint) order by (x.data->>'ts')::bigint)
    from (select data from public.sv_msgs where data->>'sid' = p_sid and (data->>'ts')::bigint > coalesce(p_since, 0) order by (data->>'ts')::bigint desc limit 200) x), '[]'::jsonb);
end $f$;

revoke execute on function public.sv_msg(text, text) from public, anon;
revoke execute on function public.sv_msgs(text, bigint) from public, anon;
grant execute on function public.sv_msg(text, text) to authenticated;
grant execute on function public.sv_msgs(text, bigint) to authenticated;
