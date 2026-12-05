-- NOT YET APPLIED. Suggestions & complaints box (anyone, logged in or not) with a staff reply the sender can read.
-- fb: one row per message, RLS on and NO policies (RPC only).  data = {id,k,t,u,tk,tech,st,rp,rts,ts}
--   k: s suggestion / c complaint / b technical problem / t note about a technician;  st: n new / r reviewing / d done
--   u: sender phone ('' when not logged in);  tk: random ticket token the device keeps locally so an anonymous sender can read the reply.
-- fb_send(k, text, token, tech)  anon + authenticated. 5..500 chars, max 3 per token per 24h, 5 per phone per 24h, 200 per hour overall.
-- fb_mine(tokens[])              anon + authenticated. rows of the caller's phone OR of the given tokens (max 20).
-- fb_list()                      staff only.   fb_reply(id, reply, status)  staff only.
create table if not exists public.fb (id text primary key, data jsonb not null, created_at timestamptz default now());
alter table public.fb enable row level security;
create index if not exists fb_u on public.fb ((data->>'u'));
create index if not exists fb_tk on public.fb ((data->>'tk'));

create or replace function public.fb_send(p_k text, p_t text, p_tk text, p_tech text default '') returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); t text := left(trim(coalesce(p_t, '')), 500); id text := gen_random_uuid()::text;
  ts bigint := (extract(epoch from now())*1000)::bigint; tk text := coalesce(p_tk, '');
begin
  if p_k not in ('s', 'c', 'b', 't') or char_length(t) < 5 then return jsonb_build_object('err', 'bad'); end if;
  if tk !~ '^[A-Za-z0-9_-]{16,64}$' then return jsonb_build_object('err', 'bad'); end if;
  if (select count(*) from public.fb where data->>'tk' = tk and (data->>'ts')::bigint > ts - 86400000) >= 3 then return jsonb_build_object('err', 'rate'); end if;
  if me is not null and (select count(*) from public.fb where data->>'u' = me and (data->>'ts')::bigint > ts - 86400000) >= 5 then return jsonb_build_object('err', 'rate'); end if;
  if (select count(*) from public.fb where (data->>'ts')::bigint > ts - 3600000) >= 200 then return jsonb_build_object('err', 'busy'); end if;
  insert into public.fb(id, data) values (id, jsonb_build_object('id', id, 'k', p_k, 't', t, 'u', coalesce(me, ''), 'tk', tk,
    'tech', case when p_k = 't' then left(trim(coalesce(p_tech, '')), 60) else '' end, 'st', 'n', 'ts', ts));
  return jsonb_build_object('ok', 1, 'id', id, 'ts', ts);
end $f$;

create or replace function public.fb_mine(p_tks text[] default '{}') returns jsonb
language plpgsql stable security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); tks text[] := coalesce(p_tks[1:20], '{}');
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.data->>'id', 'k', x.data->>'k', 't', x.data->>'t', 'tech', x.data->>'tech', 'st', x.data->>'st',
      'rp', coalesce(x.data->>'rp', ''), 'rts', coalesce((x.data->>'rts')::bigint, 0), 'ts', (x.data->>'ts')::bigint) order by (x.data->>'ts')::bigint desc)
    from (select data from public.fb where (me is not null and data->>'u' = me) or data->>'tk' = any(tks) order by (data->>'ts')::bigint desc limit 50) x), '[]'::jsonb);
end $f$;

create or replace function public.fb_list() returns jsonb
language plpgsql stable security definer set search_path to 'public' as $f$
begin
  if not public.is_staff() then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(x.data order by (x.data->>'ts')::bigint desc) from (select data from public.fb order by (data->>'ts')::bigint desc limit 300) x), '[]'::jsonb);
end $f$;

create or replace function public.fb_reply(p_id text, p_rp text, p_st text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare ts bigint := (extract(epoch from now())*1000)::bigint; r text := left(trim(coalesce(p_rp, '')), 500);
begin
  if not public.is_staff() then return jsonb_build_object('err', 'auth'); end if;
  if p_st not in ('n', 'r', 'd') then return jsonb_build_object('err', 'bad'); end if;
  update public.fb set data = data || jsonb_build_object('st', p_st) || case when r <> '' then jsonb_build_object('rp', r, 'rts', ts) else '{}'::jsonb end where id = p_id;
  if not found then return jsonb_build_object('err', 'gone'); end if;
  return jsonb_build_object('ok', 1);
end $f$;

revoke execute on function public.fb_send(text, text, text, text) from public;
revoke execute on function public.fb_mine(text[]) from public;
revoke execute on function public.fb_list() from public, anon;
revoke execute on function public.fb_reply(text, text, text) from public, anon;
grant execute on function public.fb_send(text, text, text, text) to anon, authenticated;
grant execute on function public.fb_mine(text[]) to anon, authenticated;
grant execute on function public.fb_list() to authenticated;
grant execute on function public.fb_reply(text, text, text) to authenticated;
