-- APPLIED (migration name stories_seen). Stories (24h photo/video from anyone who has a published listing) + "last seen" for users.
-- stories:     (id text pk, data jsonb)  data = {id,u,m,k,c,ts,ex,hid}   RLS on, NO policies (RPC only).
--   u: publisher phone   m: media url (project 'media' bucket)   k: i image / v video   c: caption (<=120)   ts/ex: created / expires (ms)   hid: 1 when hidden by reports
-- story_seen:  one row per (story, viewer phone)  -> view counter for the owner
-- story_rp:    one row per (story, reporter phone) -> 3 distinct reports hide the story until staff look
-- seen:        (phone pk, ls bigint, hide bool)   last seen per user; readable ONLY through seen_get() which honours "hide my last seen"
-- story_add(url, kind, caption)   authenticated. needs a live listing (staff exempt). max 3 per 24h per user. url must be from our storage.
-- story_feed()                    anon + authenticated. active stories (not banned, not hidden) + my seen flags + view count for the owner/staff.
-- story_view(id)                  authenticated. records a view once.
-- story_del(id)                   owner or staff.      story_report(id)  authenticated, once per reporter.
-- touch_seen(hide)                authenticated. updates last seen (throttled to once / 4 min); hide=true/false sets the privacy flag.
-- seen_get(phones[])              anon + authenticated. {phone: last-seen ms} for visible phones that did not hide it (max 60).
create table if not exists public.stories (id text primary key, data jsonb not null, created_at timestamptz default now());
create table if not exists public.story_seen (sid text not null, who text not null, ts bigint not null, primary key (sid, who));
create table if not exists public.story_rp (sid text not null, who text not null, ts bigint not null, primary key (sid, who));
create table if not exists public.seen (phone text primary key, ls bigint not null default 0, hide boolean not null default false);
alter table public.stories enable row level security;
alter table public.story_seen enable row level security;
alter table public.story_rp enable row level security;
alter table public.seen enable row level security;
create index if not exists stories_u on public.stories ((data->>'u'));
create index if not exists stories_ex on public.stories (((data->>'ex')::bigint));

create or replace function public.story_add(p_url text, p_kind text, p_cap text default '') returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); id text := gen_random_uuid()::text; now_ms bigint := (extract(epoch from now())*1000)::bigint;
  cap text := left(trim(coalesce(p_cap, '')), 120);
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  if public.is_banned_phone(me) then return jsonb_build_object('err', 'auth'); end if;
  if p_kind not in ('i', 'v') or p_url !~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/media/[A-Za-z0-9._/-]{3,200}$' then return jsonb_build_object('err', 'bad'); end if;
  if not public.is_staff() and not exists (select 1 from public.props where data->>'owner' = me and public.ji(data->'ok') = 1) then return jsonb_build_object('err', 'nolisting'); end if;
  if (select count(*) from public.stories where data->>'u' = me and (data->>'ts')::bigint > now_ms - 86400000) >= 3 then return jsonb_build_object('err', 'rate'); end if;
  insert into public.stories(id, data) values (id, jsonb_build_object('id', id, 'u', me, 'm', p_url, 'k', p_kind, 'c', cap, 'ts', now_ms, 'ex', now_ms + 86400000));
  return jsonb_build_object('ok', 1, 'id', id);
end $f$;

create or replace function public.story_feed() returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); now_ms bigint := (extract(epoch from now())*1000)::bigint; staff boolean := public.is_staff();
begin
  delete from public.stories where (data->>'ex')::bigint < now_ms - 172800000;
  return coalesce((select jsonb_agg(jsonb_build_object('id', s.data->>'id', 'u', s.data->>'u', 'm', s.data->>'m', 'k', s.data->>'k', 'c', s.data->>'c', 'ts', (s.data->>'ts')::bigint,
      'ex', (s.data->>'ex')::bigint,
      'sn', case when me is not null and exists (select 1 from public.story_seen v where v.sid = s.id and v.who = me) then 1 else 0 end,
      'vw', case when s.data->>'u' = me or staff then (select count(*) from public.story_seen v where v.sid = s.id) else null end)
      order by (s.data->>'ts')::bigint desc)
    from (select * from public.stories where (data->>'ex')::bigint > now_ms and coalesce(data->>'hid', '0') <> '1' and not public.is_banned_phone(data->>'u') order by (data->>'ts')::bigint desc limit 120) s), '[]'::jsonb);
end $f$;

create or replace function public.story_view(p_id text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null then return jsonb_build_object('ok', 1); end if;
  insert into public.story_seen(sid, who, ts) select p_id, me, (extract(epoch from now())*1000)::bigint
    where exists (select 1 from public.stories where id = p_id) on conflict do nothing;
  return jsonb_build_object('ok', 1);
end $f$;

create or replace function public.story_del(p_id text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  delete from public.stories where id = p_id and (data->>'u' = me or public.is_staff());
  if not found then return jsonb_build_object('err', 'gone'); end if;
  delete from public.story_seen where sid = p_id; delete from public.story_rp where sid = p_id;
  return jsonb_build_object('ok', 1);
end $f$;

create or replace function public.story_report(p_id text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); n int;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  insert into public.story_rp(sid, who, ts) select p_id, me, (extract(epoch from now())*1000)::bigint
    where exists (select 1 from public.stories where id = p_id) on conflict do nothing;
  select count(*) into n from public.story_rp where sid = p_id;
  if n >= 3 then update public.stories set data = data || '{"hid":1}'::jsonb where id = p_id; end if;
  return jsonb_build_object('ok', 1);
end $f$;

create or replace function public.touch_seen(p_hide boolean default null) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); now_ms bigint := (extract(epoch from now())*1000)::bigint;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  if p_hide is null then
    insert into public.seen(phone, ls) values (me, now_ms)
      on conflict (phone) do update set ls = now_ms where public.seen.ls < now_ms - 240000;
  else
    insert into public.seen(phone, ls, hide) values (me, now_ms, p_hide)
      on conflict (phone) do update set ls = now_ms, hide = p_hide;
  end if;
  return jsonb_build_object('ok', 1, 'hide', (select hide from public.seen where phone = me));
end $f$;

create or replace function public.seen_get(p_phones text[]) returns jsonb
language sql stable security definer set search_path to 'public' as $f$
  select coalesce(jsonb_object_agg(s.phone, s.ls), '{}'::jsonb)
  from public.seen s
  where s.phone = any(coalesce(p_phones[1:60], '{}')) and not s.hide
    and (s.phone = public.my_phone() or s.phone in (select public.visible_phones()))
$f$;

revoke execute on function public.story_add(text, text, text) from public, anon;
revoke execute on function public.story_feed() from public;
revoke execute on function public.story_view(text) from public, anon;
revoke execute on function public.story_del(text) from public, anon;
revoke execute on function public.story_report(text) from public, anon;
revoke execute on function public.touch_seen(boolean) from public, anon;
revoke execute on function public.seen_get(text[]) from public;
grant execute on function public.story_add(text, text, text) to authenticated;
grant execute on function public.story_feed() to anon, authenticated;
grant execute on function public.story_view(text) to authenticated;
grant execute on function public.story_del(text) to authenticated;
grant execute on function public.story_report(text) to authenticated;
grant execute on function public.touch_seen(boolean) to authenticated;
grant execute on function public.seen_get(text[]) to anon, authenticated;
