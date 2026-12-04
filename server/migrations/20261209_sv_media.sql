-- DRAFT (not applied). Photos / short videos attached to a service request so the technician understands the problem.
-- private bucket "svmedia", path = <auth uid>/<request id>/<file>. Readable by: the owner, staff, any technician who was OFFERED the request
-- (nearest 3, approved) and the technician who accepted it. Max 30 MB per file; jpeg / mp4 / quicktime / webm.
-- svc.data.md = [{p: path, t: 'i'|'v'}] (max 4), validated by svc_guard (path must be under the caller's uid and the request's own id);
-- the offer copies md so offered technicians can see the media before accepting.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('svmedia', 'svmedia', false, 31457280, array['image/jpeg','video/mp4','video/quicktime','video/webm']) on conflict (id) do nothing;
drop policy if exists svmedia_ins on storage.objects;
drop policy if exists svmedia_sel on storage.objects;
drop policy if exists svmedia_del on storage.objects;
create policy svmedia_ins on storage.objects for insert to authenticated
  with check (bucket_id = 'svmedia' and (storage.foldername(name))[1] = auth.uid()::text and public.my_phone() is not null);
create policy svmedia_sel on storage.objects for select to authenticated
  using (bucket_id = 'svmedia' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff()
    or exists (select 1 from public.sv_offers o where o.data->>'tid' = public.my_phone() and o.data->>'sid' = (storage.foldername(name))[2])
    or exists (select 1 from public.svc s where s.id = (storage.foldername(name))[2] and s.data->>'tech' = public.my_phone())));
create policy svmedia_del on storage.objects for delete to authenticated
  using (bucket_id = 'svmedia' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff()));

do $m$
declare g text := pg_get_functiondef('public.svc_guard()'::regprocedure); d text := pg_get_functiondef('public.sv_dispatch(text)'::regprocedure);
  go text := '''note'',left(coalesce(new.data->>''note'',''''),500),';
  gn text := '''note'',left(coalesce(new.data->>''note'',''''),500),
      ''md'',coalesce((select jsonb_agg(q.x) from (select jsonb_build_object(''p'',m->>''p'',''t'',m->>''t'') as x from jsonb_array_elements(case when jsonb_typeof(new.data->''md'')=''array'' then new.data->''md'' else ''[]''::jsonb end) m where (m->>''p'') ~ (''^''||auth.uid()::text||''/''||new.id||''/[A-Za-z0-9._-]{1,40}$'') and (m->>''t'') in (''i'',''v'') limit 4) q),''[]''::jsonb),';
  dof text := '''ks'', s.data->''ks'', ''km'', round(r.d, 1), ''ap'', ap';
  dnf text := '''ks'', s.data->''ks'', ''km'', round(r.d, 1), ''ap'', ap, ''md'', coalesce(s.data->''md'', ''[]''::jsonb)';
begin
  if position('''md''' in g) = 0 then
    if position(go in g) = 0 then raise exception 'svc_guard pattern missing'; end if;
    execute replace(g, go, gn);
  end if;
  if position('''md''' in d) = 0 then
    if position(dof in d) = 0 then raise exception 'sv_dispatch pattern missing'; end if;
    execute replace(d, dof, dnf);
  end if;
end $m$;
