-- DRAFT (not applied to production). Technicians feature, phase 1: registration + admin review.
-- public.techs (id = the technician's phone, data: u,n,ks[],la,lo,rad,on,doc,ok,pd,rj,rr,rt{n,s},jobs,ts).
--   techs_guard: a user may create only their own row (id = phone), edit only their own data; approval fields (ok/pd/rj/rr), rating and
--   job counters are server-owned. Changing services, name or ID document sends an approved technician back to review.
--   A technician can switch "on" (available) only while approved.
-- private storage bucket "kyc": ID photos. Owner (folder = auth.uid()) and staff can read; nobody else.
-- Dispatch (offers, accept, rating) comes in later phases.

create table if not exists public.techs (id text primary key, data jsonb not null, updated_at timestamptz default now());
alter table public.techs enable row level security;

create or replace function public.techs_clean(d jsonb) returns jsonb
language plpgsql immutable set search_path to 'public' as $f$
declare la numeric; lo numeric; rad int; ks jsonb; doc text;
begin
  la := case when coalesce(d->>'la','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'la')::numeric end;
  lo := case when coalesce(d->>'lo','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'lo')::numeric end;
  if la is null or lo is null or la not between 28 and 38 or lo not between 38 and 49 then la := null; lo := null; end if;
  rad := case when coalesce(d->>'rad','') ~ '^[0-9]+$' then least(50, greatest(1, (d->>'rad')::int)) else 10 end;
  select coalesce(jsonb_agg(distinct k), '[]'::jsonb) into ks
    from jsonb_array_elements_text(case when jsonb_typeof(d->'ks') = 'array' then d->'ks' else '[]'::jsonb end) k
    where k in ('el','wt','net','cl','mv','pt');
  doc := case when coalesce(d->>'doc','') ~ '^[0-9a-f-]{36}/[A-Za-z0-9._-]{1,80}$' then d->>'doc' else '' end;
  return jsonb_build_object('n', left(trim(coalesce(d->>'n','')), 60), 'ks', ks, 'la', la, 'lo', lo, 'rad', rad,
                            'on', case when public.ji(d->'on') = 1 then 1 else 0 end, 'doc', doc);
end $f$;

create or replace function public.techs_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); c jsonb; big boolean;
begin
  if public.is_service() or public.is_staff() then new.updated_at := now(); return new; end if;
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

drop trigger if exists techs_guard on public.techs;
create trigger techs_guard before insert or update on public.techs for each row execute function public.techs_guard();
revoke execute on function public.techs_guard() from public, anon, authenticated;
revoke execute on function public.techs_clean(jsonb) from public, anon, authenticated;

drop policy if exists techs_read on public.techs;
drop policy if exists techs_insert on public.techs;
drop policy if exists techs_update on public.techs;
drop policy if exists techs_delete on public.techs;
create policy techs_read   on public.techs for select to authenticated using ((data->>'u') = public.my_phone() or public.is_staff());
create policy techs_insert on public.techs for insert to authenticated with check (public.my_phone() is not null);
create policy techs_update on public.techs for update to authenticated using ((data->>'u') = public.my_phone() or public.is_staff());
create policy techs_delete on public.techs for delete to authenticated using (public.is_staff());

-- private bucket for ID photos
insert into storage.buckets (id, name, public) values ('kyc', 'kyc', false) on conflict (id) do nothing;
drop policy if exists kyc_ins on storage.objects;
drop policy if exists kyc_sel on storage.objects;
drop policy if exists kyc_del on storage.objects;
create policy kyc_ins on storage.objects for insert to authenticated
  with check (bucket_id = 'kyc' and (storage.foldername(name))[1] = auth.uid()::text and public.my_phone() is not null);
create policy kyc_sel on storage.objects for select to authenticated
  using (bucket_id = 'kyc' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff()));
create policy kyc_del on storage.objects for delete to authenticated
  using (bucket_id = 'kyc' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff()));
