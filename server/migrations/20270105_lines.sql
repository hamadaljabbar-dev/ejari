-- Commute lines board (phase 2b): drivers post a daily line, people without a car post a request. Not applied to production.
-- ln_posts is the public board (no owner identity). A driver's phone is public by design; a seeker's phone is NOT in this table.
-- ln_priv (id -> owner, phone) and ln_req (phone requests) are closed: RLS on, no policy, no grants. Everything goes through RPCs.
-- Posts need staff approval (ok), expire 30 days after the last renewal (ex, ms), and an owner has at most 3.
create table if not exists public.ln_posts (id text primary key, data jsonb not null);
create table if not exists public.ln_priv (id text primary key, u text not null, ph text not null);
create table if not exists public.ln_req (id text primary key, post text not null, rq text not null, dpost text not null, st text not null default 'w', ts bigint not null, unique (post, rq));
create index if not exists ln_priv_u on public.ln_priv (u);
create index if not exists ln_req_rq_ts on public.ln_req (rq, ts desc);
create index if not exists ln_posts_ex on public.ln_posts (((data->>'ex')::bigint));
alter table public.ln_posts enable row level security;
alter table public.ln_priv enable row level security;
alter table public.ln_req enable row level security;
revoke all on public.ln_posts, public.ln_priv, public.ln_req from anon, authenticated;
grant select on public.ln_posts to anon, authenticated;
drop policy if exists ln_read on public.ln_posts;
create policy ln_read on public.ln_posts for select to anon, authenticated
  using ((public.ji(data->'ok') = 1 and (data->>'ex')::bigint > (extract(epoch from now())*1000)::bigint) or public.is_staff());

create or replace function public.ln_clean(p jsonb) returns jsonb
language plpgsql immutable set search_path to 'public' as $f$
declare k text := p->>'k'; fa text := left(trim(coalesce(p->>'fa','')), 40); tt text := left(trim(coalesce(p->>'to','')), 60);
  hf text := p->>'hf'; ht text := coalesce(p->>'ht',''); dy jsonb; raw jsonb := case when jsonb_typeof(p->'dy') = 'array' then p->'dy' else '[]'::jsonb end;
  st int := 0; pr int := 0; sh int := 1;
begin
  if k is null or k not in ('d','s') then raise exception 'bad_kind'; end if;
  if fa = '' or tt = '' then raise exception 'bad_route'; end if;
  if hf is null or hf !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then raise exception 'bad_time'; end if;
  if ht <> '' and ht !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then raise exception 'bad_time'; end if;
  if exists (select 1 from jsonb_array_elements_text(raw) x where x !~ '^[0-6]$') then raise exception 'bad_days'; end if;
  select coalesce(jsonb_agg(d order by d), '[]'::jsonb) into dy from (select distinct x::int d from jsonb_array_elements_text(raw) x) s;
  if jsonb_array_length(dy) not between 1 and 7 then raise exception 'bad_days'; end if;
  if k = 'd' then
    if coalesce(p->>'st','') !~ '^[1-8]$' then raise exception 'bad_seats'; end if;
    st := (p->>'st')::int;
    if coalesce(p->>'pr','0') !~ '^[0-9]{1,7}$' or coalesce(p->>'pr','0')::int > 1000000 then raise exception 'bad_price'; end if;
    pr := coalesce(p->>'pr','0')::int;
  else
    sh := case when public.ji(p->'sh') = 1 then 1 else 0 end;
  end if;
  return jsonb_build_object('k', k, 'fa', fa, 'to', tt, 'hf', hf, 'ht', ht, 'dy', dy, 'st', st, 'pr', pr, 'sh', sh);
end $f$;

create or replace function public.ln_save(p jsonb) returns text
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); pid text := p->>'id'; c jsonb; own text; old public.ln_posts%rowtype; big boolean;
  nowms bigint := (extract(epoch from now())*1000)::bigint; hasph text;
begin
  if me is null then raise exception 'login'; end if;
  if pid is null or pid !~ '^l_[A-Za-z0-9_-]{4,40}$' then raise exception 'bad_id'; end if;
  c := public.ln_clean(p);
  select u into own from public.ln_priv where id = pid;
  if own is not null and own <> me then raise exception 'forbidden'; end if;
  hasph := case when c->>'k' = 'd' then me else '' end;
  if own is null then
    if (select count(*) from public.ln_priv where u = me) >= 3 then raise exception 'limit'; end if;
    insert into public.ln_posts(id, data) values (pid, c || jsonb_build_object('id', pid, 'ph', hasph, 'ok', 0, 'pd', 1, 'rj', 0, 'rr', '', 'ts', nowms, 'ex', nowms + 2592000000));
    insert into public.ln_priv(id, u, ph) values (pid, me, me);
  else
    select * into old from public.ln_posts where id = pid for update;
    if old.data->>'k' <> c->>'k' then raise exception 'bad_kind'; end if;
    big := (c->'fa') is distinct from (old.data->'fa') or (c->'to') is distinct from (old.data->'to') or (c->'hf') is distinct from (old.data->'hf')
        or (c->'ht') is distinct from (old.data->'ht') or (c->'dy') is distinct from (old.data->'dy') or (c->'st') is distinct from (old.data->'st') or (c->'pr') is distinct from (old.data->'pr');
    update public.ln_posts set data = old.data || c || jsonb_build_object('ph', hasph)
      || case when big then '{"ok":0,"pd":1,"rj":0,"rr":""}'::jsonb else '{}'::jsonb end where id = pid;
  end if;
  return pid;
end $f$;

create or replace function public.ln_renew(p_id text) returns void
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null then raise exception 'login'; end if;
  if not exists (select 1 from public.ln_priv where id = p_id and u = me) then raise exception 'forbidden'; end if;
  update public.ln_posts set data = data || jsonb_build_object('ex', (extract(epoch from now())*1000)::bigint + 2592000000) where id = p_id;
end $f$;

create or replace function public.ln_del(p_id text) returns void
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null then raise exception 'login'; end if;
  if not exists (select 1 from public.ln_priv where id = p_id and u = me) then raise exception 'forbidden'; end if;
  delete from public.ln_req where post = p_id or dpost = p_id;
  delete from public.ln_posts where id = p_id;
  delete from public.ln_priv where id = p_id;
end $f$;

create or replace function public.ln_mine() returns setof jsonb
language sql stable security definer set search_path to 'public' as $f$
  select p.data || jsonb_build_object('ph', v.ph) from public.ln_posts p join public.ln_priv v on v.id = p.id
   where v.u = public.my_phone() order by (p.data->>'ts')::bigint desc
$f$;

revoke all on function public.ln_save(jsonb), public.ln_renew(text), public.ln_del(text), public.ln_mine() from public, anon;
grant execute on function public.ln_save(jsonb), public.ln_renew(text), public.ln_del(text), public.ln_mine() to authenticated;

-- Review, phone requests and reveal.
create or replace function public.ln_review(p_post text, p_act text, p_reason text default '') returns void
language plpgsql security definer set search_path to 'public' as $f$
begin
  if not public.is_staff() then raise exception 'forbidden'; end if;
  if p_act = 'ok' then
    update public.ln_posts set data = data || '{"ok":1,"pd":0,"rj":0,"rr":""}'::jsonb where id = p_post;
  elsif p_act = 'rj' then
    if coalesce(trim(p_reason), '') = '' then raise exception 'reason'; end if;
    update public.ln_posts set data = data || jsonb_build_object('ok', 0, 'pd', 0, 'rj', 1, 'rr', left(trim(p_reason), 200)) where id = p_post;
  else raise exception 'bad_action'; end if;
end $f$;

create or replace function public.ln_admin() returns setof jsonb
language plpgsql stable security definer set search_path to 'public' as $f$
begin
  if not public.is_staff() then raise exception 'forbidden'; end if;
  return query select p.data || jsonb_build_object('ph', v.ph, 'u', v.u) from public.ln_posts p join public.ln_priv v on v.id = p.id order by (p.data->>'ts')::bigint desc;
end $f$;

create or replace function public.ln_ask(p_post text) returns text
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); nowms bigint := (extract(epoch from now())*1000)::bigint; dp text; tgt public.ln_posts%rowtype; tu text; rid text; cnt int;
begin
  if me is null then raise exception 'login'; end if;
  select p.id into dp from public.ln_posts p join public.ln_priv v on v.id = p.id
   where v.u = me and p.data->>'k' = 'd' and public.ji(p.data->'ok') = 1 and (p.data->>'ex')::bigint > nowms order by (p.data->>'ts')::bigint desc limit 1;
  if dp is null then raise exception 'not_driver'; end if;
  select * into tgt from public.ln_posts where id = p_post;
  if not found or tgt.data->>'k' <> 's' or public.ji(tgt.data->'ok') <> 1 or (tgt.data->>'ex')::bigint <= nowms then raise exception 'not_found'; end if;
  select u into tu from public.ln_priv where id = p_post;
  if tu = me then raise exception 'own_post'; end if;
  if public.ji(tgt.data->'sh') = 1 then raise exception 'shown'; end if;
  select id into rid from public.ln_req where post = p_post and rq = me;
  if rid is not null then return rid; end if;
  select count(*)::int into cnt from public.ln_req where rq = me and ts > nowms - 86400000;
  if cnt >= 10 then raise exception 'rate'; end if;
  rid := 'q_' || replace(gen_random_uuid()::text, '-', '');
  insert into public.ln_req(id, post, rq, dpost, st, ts) values (rid, p_post, me, dp, 'w', nowms);
  perform set_config('ejari.rpc', '1', true);
  insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k', 'lnq', 'to', tu, 'from', 'support', 'pid', rid, 'ts', nowms));
  perform set_config('ejari.rpc', '', true);
  return rid;
end $f$;

create or replace function public.ln_answer(p_req text, p_yes boolean) returns void
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); r public.ln_req%rowtype; tu text; nowms bigint := (extract(epoch from now())*1000)::bigint;
begin
  if me is null then raise exception 'login'; end if;
  select * into r from public.ln_req where id = p_req for update;
  if not found then raise exception 'not_found'; end if;
  select u into tu from public.ln_priv where id = r.post;
  if tu is distinct from me then raise exception 'forbidden'; end if;
  if r.st <> 'w' then raise exception 'closed'; end if;
  update public.ln_req set st = case when p_yes then 'y' else 'n' end where id = p_req;
  perform set_config('ejari.rpc', '1', true);
  insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k', 'lna', 'to', r.rq, 'from', 'support', 'pid', p_req, 't', case when p_yes then 'y' else 'n' end, 'ts', nowms));
  perform set_config('ejari.rpc', '', true);
end $f$;

create or replace function public.ln_phone(p_post text) returns text
language plpgsql stable security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); pl public.ln_posts%rowtype; pu text; pph text;
begin
  if me is null then raise exception 'denied'; end if;
  select * into pl from public.ln_posts where id = p_post;
  select u, ph into pu, pph from public.ln_priv where id = p_post;
  if pu is null then raise exception 'denied'; end if;
  if pu = me then return pph; end if;
  if public.ji(pl.data->'ok') <> 1 or (pl.data->>'ex')::bigint <= (extract(epoch from now())*1000)::bigint then raise exception 'denied'; end if;
  if pl.data->>'k' = 'd' or public.ji(pl.data->'sh') = 1 then return pph; end if;
  if exists (select 1 from public.ln_req where post = p_post and rq = me and st = 'y') then return pph; end if;
  raise exception 'denied';
end $f$;

create or replace function public.ln_inbox() returns setof jsonb
language sql stable security definer set search_path to 'public' as $f$
  select jsonb_build_object('id', r.id, 'post', r.post, 'dpost', r.dpost, 'st', r.st, 'ts', r.ts, 'role', 'in', 'd', (select data from public.ln_posts where id = r.dpost))
    from public.ln_req r join public.ln_priv v on v.id = r.post where v.u = public.my_phone()
  union all
  select jsonb_build_object('id', r.id, 'post', r.post, 'dpost', r.dpost, 'st', r.st, 'ts', r.ts, 'role', 'out', 'd', (select data from public.ln_posts where id = r.post))
    from public.ln_req r where r.rq = public.my_phone()
$f$;

revoke all on function public.ln_review(text, text, text), public.ln_admin(), public.ln_ask(text), public.ln_answer(text, boolean), public.ln_phone(text), public.ln_inbox() from public, anon;
grant execute on function public.ln_review(text, text, text), public.ln_admin(), public.ln_ask(text), public.ln_answer(text, boolean), public.ln_phone(text), public.ln_inbox() to authenticated;
