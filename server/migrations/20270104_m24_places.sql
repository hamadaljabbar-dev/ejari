-- 24-hour places map (phase 2a). Applied to production (m24_places); anon write privileges revoked.
-- m24_places (id = 'm_...' chosen by the owner). Approved, not hidden rows are public; owners see their own rows.
--   m24_clean: validates and bounds every field an owner can send.
--   m24_guard: an owner inserts only their own rows (max 5); approval (ok/pd/rj/rr), hiding (hd) and the report count (rc) are server-owned.
--     Changing name, category, phone or location sends an approved place back to review.
--     Staff/service/RPC writes pass through, but a place cannot be approved without a phone and coordinates.
create table if not exists public.m24_places (id text primary key, data jsonb not null, updated_at timestamptz default now());
alter table public.m24_places enable row level security;

create or replace function public.m24_clean(d jsonb) returns jsonb
language plpgsql immutable set search_path to 'public' as $f$
declare la numeric; lo numeric;
begin
  la := case when coalesce(d->>'la','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'la')::numeric end;
  lo := case when coalesce(d->>'lo','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'lo')::numeric end;
  if la is null or lo is null or la not between 28 and 38 or lo not between 38 and 49 then la := null; lo := null; end if;
  return jsonb_build_object('n', left(trim(coalesce(d->>'n','')), 60),
    'c', case when d->>'c' in ('ph','fd','fu','cr','hl','ot') then d->>'c' else 'ot' end,
    'ph', case when coalesce(d->>'ph','') ~ '^07[0-9]{9}$' then d->>'ph' else '' end,
    'la', la, 'lo', lo);
end $f$;

create or replace function public.m24_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); c jsonb; big boolean;
begin
  if public.is_service() or public.is_staff() or coalesce(current_setting('ejari.rpc', true), '') = '1' then
    if public.ji(new.data->'ok') = 1 and (coalesce(new.data->>'ph','') = '' or new.data->'la' is null or jsonb_typeof(new.data->'la') <> 'number'
       or new.data->'lo' is null or jsonb_typeof(new.data->'lo') <> 'number') then return null; end if;
    new.updated_at := now(); return new;
  end if;
  if me is null then return null; end if;
  if tg_op = 'INSERT' then
    if new.id !~ '^m_[A-Za-z0-9_-]{1,40}$' then return null; end if;
    if (select count(*) from public.m24_places where data->>'u' = me) >= 5 then return null; end if;
    c := public.m24_clean(new.data);
    new.data := c || jsonb_build_object('id', new.id, 'u', me, 'ok', 0, 'pd', 1, 'rj', 0, 'rr', '', 'hd', 0, 'rc', 0,
                                        'ts', (extract(epoch from now())*1000)::bigint);
  else
    new.id := old.id;
    if (old.data->>'u') is distinct from me then return null; end if;
    c := public.m24_clean(new.data);
    big := (c->>'n') is distinct from (old.data->>'n') or (c->>'c') is distinct from (old.data->>'c')
        or (c->>'ph') is distinct from (old.data->>'ph') or (c->'la') is distinct from (old.data->'la') or (c->'lo') is distinct from (old.data->'lo');
    new.data := c || jsonb_build_object('id', old.id, 'u', old.data->>'u', 'hd', coalesce(old.data->'hd', '0'::jsonb),
                                        'rc', coalesce(old.data->'rc', '0'::jsonb), 'ts', coalesce(old.data->'ts', '0'::jsonb));
    if big or public.ji(old.data->'rj') = 1 then
      new.data := new.data || jsonb_build_object('ok', 0, 'pd', 1, 'rj', 0, 'rr', '');
    else
      new.data := new.data || jsonb_build_object('ok', coalesce(old.data->'ok', '0'::jsonb), 'pd', coalesce(old.data->'pd', '0'::jsonb),
                                                 'rj', coalesce(old.data->'rj', '0'::jsonb), 'rr', coalesce(old.data->'rr', '""'::jsonb));
    end if;
  end if;
  new.updated_at := now();
  return new;
end $f$;

drop trigger if exists m24_guard on public.m24_places;
create trigger m24_guard before insert or update on public.m24_places for each row execute function public.m24_guard();

grant select on public.m24_places to anon;
grant select, insert, update, delete on public.m24_places to authenticated;
drop policy if exists m24_read on public.m24_places;
create policy m24_read on public.m24_places for select to anon, authenticated
  using ((public.ji(data->'ok') = 1 and public.ji(data->'hd') = 0) or (data->>'u') = public.my_phone() or public.is_staff());
drop policy if exists m24_insert on public.m24_places;
create policy m24_insert on public.m24_places for insert to authenticated with check (public.my_phone() is not null);
drop policy if exists m24_update on public.m24_places;
create policy m24_update on public.m24_places for update to authenticated
  using ((data->>'u') = public.my_phone() or public.is_staff());
drop policy if exists m24_delete on public.m24_places;
create policy m24_delete on public.m24_places for delete to authenticated using ((data->>'u') = public.my_phone() or public.is_staff());

revoke insert, update, delete, truncate, references, trigger on public.m24_places from anon;
