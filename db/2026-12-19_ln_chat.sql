-- Lines chat: in-app messages about a line post without revealing either side's phone.
-- One thread per (post, requester). Only security-definer RPCs touch the table; clients never see phones.
-- Rules mirror ln_ask: on a seeker post ('s') only a driver with an active captain post may start a thread;
-- on a captain post ('d') any signed-in user may. The post owner replies by thread id.

create table if not exists public.ln_chat (
  id bigserial primary key,
  th text not null,          -- md5(post || ':' || rq)
  post text not null,
  rq text not null,          -- requester phone (never returned)
  own text not null,         -- post owner phone (never returned)
  fo boolean not null,       -- true = sent by the owner
  t text not null,
  ts bigint not null
);
create index if not exists ln_chat_th on public.ln_chat (th, ts);
create index if not exists ln_chat_rq on public.ln_chat (rq, ts);
create index if not exists ln_chat_own on public.ln_chat (own, ts);
alter table public.ln_chat enable row level security;
revoke all on public.ln_chat from anon, authenticated;

create or replace function public.ln_chat_send(p_post text, p_th text, p_t text) returns text
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); nowms bigint := (extract(epoch from now())*1000)::bigint;
  tgt public.ln_posts%rowtype; v_own text; v_rq text; v_th text; v_fo boolean; tx text := left(trim(coalesce(p_t, '')), 1000); cnt int; ttl text;
begin
  if me is null then raise exception 'login'; end if;
  if tx = '' then raise exception 'empty'; end if;
  if coalesce(p_th, '') <> '' then
    -- reply inside an existing thread (either side)
    select c.post, c.rq, c.own into p_post, v_rq, v_own from public.ln_chat c where c.th = p_th and (c.rq = me or c.own = me) limit 1;
    if p_post is null then raise exception 'not_found'; end if;
    v_th := p_th; v_fo := (v_own = me);
  else
    select * into tgt from public.ln_posts where id = p_post;
    if not found or public.ji(tgt.data->'ok') <> 1 or (tgt.data->>'ex')::bigint <= nowms then raise exception 'not_found'; end if;
    select u into v_own from public.ln_priv where id = p_post;
    if v_own is null then raise exception 'not_found'; end if;
    if v_own = me then raise exception 'own_post'; end if;
    if tgt.data->>'k' = 's' and not exists (
      select 1 from public.ln_posts p join public.ln_priv v on v.id = p.id
       where v.u = me and p.data->>'k' = 'd' and public.ji(p.data->'ok') = 1 and (p.data->>'ex')::bigint > nowms) then
      raise exception 'not_driver';
    end if;
    v_rq := me; v_fo := false; v_th := md5(p_post || ':' || me);
  end if;
  select count(*)::int into cnt from public.ln_chat c where ((c.fo and c.own = me) or (not c.fo and c.rq = me)) and c.ts > nowms - 3600000;
  if cnt >= 60 then raise exception 'rate'; end if;
  insert into public.ln_chat(th, post, rq, own, fo, t, ts) values (v_th, p_post, v_rq, v_own, v_fo, tx, nowms);
  select coalesce(data->>'fa', '') || ' ← ' || coalesce(data->>'to', '') into ttl from public.ln_posts where id = p_post;
  perform set_config('ejari.rpc', '1', true);
  insert into public.notifs(id, data) values (gen_random_uuid()::text,
    jsonb_build_object('k', 'lnc', 'to', case when v_fo then v_rq else v_own end, 'from', 'support', 'pid', '', 't', left(coalesce(ttl, ''), 60), 'ts', nowms));
  perform set_config('ejari.rpc', '', true);
  return v_th;
end $f$;

-- my threads, newest first; no phones
create or replace function public.ln_chat_list() returns setof jsonb
language sql stable security definer set search_path to 'public' as $f$
  select jsonb_build_object('th', x.th, 'post', x.post, 'mine', x.own = public.my_phone(), 't', x.t, 'ts', x.ts, 'lf', x.fo = (x.own = public.my_phone()),
         'fa', p.data->>'fa', 'to', p.data->>'to', 'k', p.data->>'k')
    from (select distinct on (th) th, post, own, fo, t, ts from public.ln_chat
           where rq = public.my_phone() or own = public.my_phone() order by th, ts desc) x
    left join public.ln_posts p on p.id = x.post
   order by x.ts desc limit 100
$f$;

-- one thread's messages: by thread id, or by post for the requester's own thread
create or replace function public.ln_chat_get(p_th text, p_post text default null) returns setof jsonb
language sql stable security definer set search_path to 'public' as $f$
  select jsonb_build_object('me', c.fo = (c.own = public.my_phone()), 't', c.t, 'ts', c.ts)
    from public.ln_chat c
   where c.th = coalesce(nullif(p_th, ''), md5(coalesce(p_post, '') || ':' || coalesce(public.my_phone(), '')))
     and (c.rq = public.my_phone() or c.own = public.my_phone())
   order by c.ts limit 500
$f$;

revoke all on function public.ln_chat_send(text, text, text), public.ln_chat_list(), public.ln_chat_get(text, text) from public, anon;
grant execute on function public.ln_chat_send(text, text, text), public.ln_chat_list(), public.ln_chat_get(text, text) to authenticated;
