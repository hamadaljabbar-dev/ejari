-- APPLIED to production (sv_track). Live technician location for the customer while a job is in progress.
-- public.sv_loc (id = svc request id, data {la,lo,ts}) has RLS enabled and NO policies: nobody reads or writes it directly.
--   sv_loc_set(sid, la, lo): only the assigned technician, only while the request is 'prog' (in progress).
--   sv_loc_get(sid): only the requester of that request (or staff), only while 'prog'.
--   The row is deleted as soon as the request leaves 'prog' (done / cancelled).
create table if not exists public.sv_loc (id text primary key, data jsonb not null, updated_at timestamptz default now());
alter table public.sv_loc enable row level security;

create or replace function public.sv_loc_set(p_sid text, p_la numeric, p_lo numeric) returns boolean
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null or p_la is null or p_lo is null or p_la not between 28 and 38 or p_lo not between 38 and 49 then return false; end if;
  if not exists(select 1 from public.svc where id = p_sid and data->>'tech' = me and data->>'st' = 'prog') then return false; end if;
  insert into public.sv_loc(id, data, updated_at)
  values (p_sid, jsonb_build_object('la', round(p_la, 5), 'lo', round(p_lo, 5), 'ts', (extract(epoch from now())*1000)::bigint), now())
  on conflict (id) do update set data = excluded.data, updated_at = now();
  return true;
end $f$;

create or replace function public.sv_loc_get(p_sid text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); r jsonb;
begin
  if me is null then return null; end if;
  if not exists(select 1 from public.svc where id = p_sid and data->>'st' = 'prog' and (data->>'u' = me or public.is_staff())) then return null; end if;
  select data into r from public.sv_loc where id = p_sid;
  return r;
end $f$;

create or replace function public.svc_loc_clean() returns trigger
language plpgsql security definer set search_path to 'public' as $f$
begin
  delete from public.sv_loc where id = new.id;
  return new;
end $f$;
drop trigger if exists svc_loc_clean on public.svc;
create trigger svc_loc_clean after update on public.svc for each row when (new.data->>'st' is distinct from 'prog') execute function public.svc_loc_clean();

revoke execute on function public.sv_loc_set(text, numeric, numeric) from public, anon;
revoke execute on function public.sv_loc_get(text) from public, anon;
revoke execute on function public.svc_loc_clean() from public, anon, authenticated;
grant execute on function public.sv_loc_set(text, numeric, numeric) to authenticated;
grant execute on function public.sv_loc_get(text) to authenticated;
