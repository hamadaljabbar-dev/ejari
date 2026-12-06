-- NOT YET APPLIED (migration name story_can). Anyone with an active listing (property, market item, car) can post stories.
create or replace function public.story_elig(me text) returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.is_staff()
   or exists (select 1 from public.props where data->>'owner' = me and public.ji(data->'ok') = 1)
   or exists (select 1 from public.market where data->>'u' = me and data->>'st' = 'a' and (data->>'ex')::bigint > (extract(epoch from now())*1000)::bigint and coalesce(data->>'hid','0') <> '1')
   or exists (select 1 from public.cars where data->>'u' = me and data->>'st' = 'a' and (data->>'ex')::bigint > (extract(epoch from now())*1000)::bigint and coalesce(data->>'hid','0') <> '1');
$$;
revoke all on function public.story_elig(text) from public, anon, authenticated;

create or replace function public.story_can() returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.my_phone() is not null and not public.is_banned_phone(public.my_phone()) and public.story_elig(public.my_phone());
$$;
grant execute on function public.story_can() to authenticated;

create or replace function public.story_add(p_url text, p_kind text, p_cap text default '') returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare me text := public.my_phone(); id text := gen_random_uuid()::text; now_ms bigint := (extract(epoch from now())*1000)::bigint;
  cap text := left(trim(coalesce(p_cap, '')), 120);
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  if public.is_banned_phone(me) then return jsonb_build_object('err', 'auth'); end if;
  if p_kind not in ('i', 'v') or p_url !~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/media/[A-Za-z0-9._/-]{3,200}$' then return jsonb_build_object('err', 'bad'); end if;
  if not public.story_elig(me) then return jsonb_build_object('err', 'nolisting'); end if;
  if (select count(*) from public.stories where data->>'u' = me and (data->>'ts')::bigint > now_ms - 86400000) >= 3 then return jsonb_build_object('err', 'rate'); end if;
  insert into public.stories(id, data) values (id, jsonb_build_object('id', id, 'u', me, 'm', p_url, 'k', p_kind, 'c', cap, 'ts', now_ms, 'ex', now_ms + 86400000));
  return jsonb_build_object('ok', 1, 'id', id);
end $$;
