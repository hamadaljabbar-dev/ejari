-- 2026-12-24 APPLIED (migration story_link): stories carry an optional validated link to the owner's listing (data.lk); story_feed returns it.
-- Stories shared from a listing carry a link to it (data.lk = 'p:<props.id>' | 'm:<market.id>' | 'c:<cars.id>').
-- story_add gets an optional 4th arg p_lk, validated: format + the caller must own that listing. story_feed returns 'lk'.
-- The old 3-arg story_add is dropped (the new one has a default, so existing 3-arg calls still resolve).

drop function if exists public.story_add(text, text, text);
create or replace function public.story_add(p_url text, p_kind text, p_cap text default '', p_lk text default '') returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); id text := gen_random_uuid()::text; now_ms bigint := (extract(epoch from now())*1000)::bigint;
  cap text := left(trim(coalesce(p_cap, '')), 120); lk text := coalesce(p_lk, ''); okl boolean := true;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  if public.is_banned_phone(me) then return jsonb_build_object('err', 'auth'); end if;
  if p_kind not in ('i', 'v') or p_url !~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/media/[A-Za-z0-9._/-]{3,200}$' then return jsonb_build_object('err', 'bad'); end if;
  if lk <> '' then
    if lk !~ '^[pmc]:[A-Za-z0-9-]{1,40}$' then return jsonb_build_object('err', 'bad'); end if;
    okl := case left(lk, 1)
      when 'p' then exists (select 1 from public.props where id = substr(lk, 3) and data->>'owner' = me and public.ji(data->'ok') = 1)
      when 'm' then exists (select 1 from public.market where id = substr(lk, 3) and data->>'u' = me and data->>'st' = 'a')
      else exists (select 1 from public.cars where id = substr(lk, 3) and data->>'u' = me and data->>'st' = 'a') end;
    if not okl then return jsonb_build_object('err', 'bad'); end if;
  end if;
  if not public.story_elig(me) then return jsonb_build_object('err', 'nolisting'); end if;
  if (select count(*) from public.stories where data->>'u' = me and (data->>'ts')::bigint > now_ms - 86400000) >= 3 then return jsonb_build_object('err', 'rate'); end if;
  insert into public.stories(id, data) values (id, jsonb_build_object('id', id, 'u', me, 'm', p_url, 'k', p_kind, 'c', cap, 'ts', now_ms, 'ex', now_ms + 86400000) || case when lk <> '' then jsonb_build_object('lk', lk) else '{}'::jsonb end);
  return jsonb_build_object('ok', 1, 'id', id);
end $f$;
revoke execute on function public.story_add(text, text, text, text) from public, anon;
grant execute on function public.story_add(text, text, text, text) to authenticated;

create or replace function public.story_feed() returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); now_ms bigint := (extract(epoch from now())*1000)::bigint; staff boolean := public.is_staff();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', s.data->>'id', 'u', s.data->>'u', 'm', s.data->>'m', 'k', s.data->>'k', 'c', s.data->>'c', 'ts', (s.data->>'ts')::bigint,
      'ex', (s.data->>'ex')::bigint, 'lk', coalesce(s.data->>'lk', ''),
      'sn', case when me is not null and exists (select 1 from public.story_seen v where v.sid = s.id and v.who = me) then 1 else 0 end,
      'vw', case when s.data->>'u' = me or staff then (select count(*) from public.story_seen v where v.sid = s.id) else null end)
      order by (s.data->>'ts')::bigint desc)
    from (select * from public.stories where (data->>'ex')::bigint > now_ms and coalesce(data->>'hid', '0') <> '1' and not public.is_banned_phone(data->>'u') order by (data->>'ts')::bigint desc limit 120) s), '[]'::jsonb);
end $f$;
