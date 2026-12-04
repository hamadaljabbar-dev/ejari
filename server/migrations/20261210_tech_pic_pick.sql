-- DRAFT (not applied). Technician profile photo + customers can pick a technician from a list (or keep "nearest").
-- techs.data.pic = "<uid>/<file>" in private bucket "tpic" (jpeg, 2 MB). Changing an existing photo sends the technician back to review (like doc/name/services);
--   adding the first photo to an already approved technician does NOT unapprove them (the 2 existing technicians).
-- tpic is readable by the owner, staff, and (via tpic_ok, security definer) any signed-in user for APPROVED technicians' photos only.
-- tc_list(la, lo, k): approved + available technicians whose own radius covers (la, lo) and who offer service k, nearest first.
--   Returns display data only (name, photo path, services, rating, jobs, km, phone), never the ID document or exact coordinates.
-- svc.data.pick = technician phone chosen by the customer: sv_dispatch then offers only that technician (if eligible).
-- sv_near(sid): the customer drops the pick and re-dispatches to the 3 nearest.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('tpic', 'tpic', false, 2097152, array['image/jpeg']) on conflict (id) do nothing;

create or replace function public.tpic_ok(p text) returns boolean
language sql stable security definer set search_path to 'public' as $f$
  select exists (select 1 from public.techs t where t.data->>'pic' = p and public.ji(t.data->'ok') = 1)
$f$;
revoke execute on function public.tpic_ok(text) from public, anon;
grant execute on function public.tpic_ok(text) to authenticated;

drop policy if exists tpic_ins on storage.objects;
drop policy if exists tpic_sel on storage.objects;
drop policy if exists tpic_upd on storage.objects;
drop policy if exists tpic_del on storage.objects;
create policy tpic_ins on storage.objects for insert to authenticated
  with check (bucket_id = 'tpic' and (storage.foldername(name))[1] = auth.uid()::text and public.my_phone() is not null);
create policy tpic_sel on storage.objects for select to authenticated
  using (bucket_id = 'tpic' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff() or public.tpic_ok(name)));
create policy tpic_del on storage.objects for delete to authenticated
  using (bucket_id = 'tpic' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff()));

do $m$
declare tc text := pg_get_functiondef('public.techs_clean(jsonb)'::regprocedure); tg text := pg_get_functiondef('public.techs_guard()'::regprocedure);
  sg text := pg_get_functiondef('public.svc_guard()'::regprocedure); sd text := pg_get_functiondef('public.sv_dispatch(text)'::regprocedure);
  a1 text := '''doc'', doc)'; b1 text := '''doc'', doc, ''pic'', case when coalesce(d->>''pic'','''') ~ ''^[0-9a-f-]{36}/[A-Za-z0-9._-]{1,80}$'' then d->>''pic'' else '''' end)';
  a2 text := 'or (c->>''n'') is distinct from (old.data->>''n'');'; b2 text := 'or (c->>''n'') is distinct from (old.data->>''n'') or (coalesce(old.data->>''pic'','''') <> '''' and (c->>''pic'') is distinct from (old.data->>''pic''));';
  a3 text := '''ph'',case when new.data->>''ph'''; b3 text := '''pick'',case when new.data->>''pick'' ~ ''^07[0-9]{9}$'' then new.data->>''pick'' end,
      ''ph'',case when new.data->>''ph''';
  a4 text := 'and t.data->>''u'' is distinct from s.data->>''u'''; b4 text := 'and t.data->>''u'' is distinct from s.data->>''u'' and (coalesce(s.data->>''pick'','''') = '''' or t.data->>''u'' = s.data->>''pick'')';
begin
  if position('''pic''' in tc) = 0 then
    if position(a1 in tc) = 0 then raise exception 'techs_clean pattern missing'; end if;
    execute replace(tc, a1, b1);
  end if;
  if position('''pic''' in tg) = 0 then
    if position(a2 in tg) = 0 then raise exception 'techs_guard pattern missing'; end if;
    execute replace(tg, a2, b2);
  end if;
  if position('''pick''' in sg) = 0 then
    if position(a3 in sg) = 0 then raise exception 'svc_guard pattern missing'; end if;
    execute replace(sg, a3, b3);
  end if;
  if position('''pick''' in sd) = 0 then
    if position(a4 in sd) = 0 then raise exception 'sv_dispatch pattern missing'; end if;
    execute replace(sd, a4, b4);
  end if;
end $m$;

create or replace function public.tc_list(p_la numeric, p_lo numeric, p_k text) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null or p_la is null or p_lo is null then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(x.j order by x.d) from (
    select public.km(p_la, p_lo, (t.data->>'la')::numeric, (t.data->>'lo')::numeric) as d,
      jsonb_build_object('id', t.id, 'u', t.data->>'u', 'n', t.data->>'n', 'pic', coalesce(t.data->>'pic', ''), 'ks', t.data->'ks',
        'rt', coalesce(t.data->'rt', '{"n":0,"s":0}'::jsonb), 'jobs', coalesce(t.data->'jobs', '0'::jsonb),
        'km', round(public.km(p_la, p_lo, (t.data->>'la')::numeric, (t.data->>'lo')::numeric), 1)) as j
    from public.techs t
    where public.ji(t.data->'ok') = 1 and public.ji(t.data->'on') = 1 and t.data->>'u' is distinct from me
      and (t.data->>'la') ~ '^-?[0-9]+(\.[0-9]+)?$' and (t.data->>'lo') ~ '^-?[0-9]+(\.[0-9]+)?$'
      and (coalesce(p_k, '') = '' or coalesce(t.data->'ks', '[]'::jsonb) ? p_k)
  ) x where x.d <= coalesce((select (t2.data->>'rad')::numeric from public.techs t2 where t2.data->>'u' = x.j->>'u'), 10) limit 40), '[]'::jsonb);
end $f$;
revoke execute on function public.tc_list(numeric, numeric, text) from public, anon;
grant execute on function public.tc_list(numeric, numeric, text) to authenticated;

create or replace function public.sv_near(p_sid text) returns int
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); s record;
begin
  if me is null then return 0; end if;
  select * into s from public.svc where id = p_sid and data->>'u' = me and data->>'st' = 'new' and not (data ? 'tech');
  if not found then return 0; end if;
  perform set_config('ejari.rpc', '1', true);
  update public.svc set data = data - 'pick' where id = p_sid;
  update public.sv_offers set data = data || '{"st":"x"}'::jsonb where data->>'sid' = p_sid and data->>'st' = 'o';
  perform set_config('ejari.rpc', '', true);
  return public.sv_dispatch(p_sid);
end $f$;
revoke execute on function public.sv_near(text) from public, anon;
grant execute on function public.sv_near(text) to authenticated;
