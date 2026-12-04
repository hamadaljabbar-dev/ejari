-- PENDING. Vehicle type + profile bio for technicians, and sv_threads (the message folder). Vehicle type for transport services (mv = furniture moving, rb = debris removal).
-- Vehicle keys: st (ستوتة), kk (كيا حمل), pk (بيك أب), tr (شاحنة), dp (قلاب).
-- techs.data.vh = array of vehicle keys the technician owns (changing it does NOT send the technician back to review).
-- svc.data.vh = the single vehicle key the customer needs. sv_dispatch/tc_list then offer only technicians who declared that vehicle;
--   technicians who never declared any vehicle (legacy rows) still match so nobody silently loses requests.
-- techs.data.bio = free text profile description (300 chars, optional, shown to customers in the technician list).
-- sv_threads(): the caller's service conversations (as customer or technician) with the last message, for the Messages folder.
-- sv_offers carry vh so the technician sees it before accepting; sv_accept already returns the whole svc row.
do $m$
declare tc text := pg_get_functiondef('public.techs_clean(jsonb)'::regprocedure); sg text := pg_get_functiondef('public.svc_guard()'::regprocedure);
  sd text := pg_get_functiondef('public.sv_dispatch(text)'::regprocedure);
  a1 text := '''doc'', doc, ''pic'',';
  b1 text := '''doc'', doc, ''vh'', coalesce((select jsonb_agg(distinct v) from jsonb_array_elements_text(case when jsonb_typeof(d->''vh'') = ''array'' then d->''vh'' else ''[]''::jsonb end) v where v in (''st'',''kk'',''pk'',''tr'',''dp'')), ''[]''::jsonb), ''bio'', left(trim(coalesce(d->>''bio'', '''')), 300), ''pic'',';
  a2 text := '''pick'',case when new.data->>''pick''';
  b2 text := '''vh'',case when new.data->>''vh'' in (''st'',''kk'',''pk'',''tr'',''dp'') then new.data->>''vh'' end,
      ''pick'',case when new.data->>''pick''';
  a3 text := 't.data->>''u'' = s.data->>''pick'')';
  b3 text := 't.data->>''u'' = s.data->>''pick'') and (coalesce(s.data->>''vh'','''') = '''' or jsonb_array_length(coalesce(t.data->''vh'', ''[]''::jsonb)) = 0 or coalesce(t.data->''vh'', ''[]''::jsonb) ? (s.data->>''vh''))';
  a4 text := '''md'', coalesce(s.data->''md'', ''[]''::jsonb)));';
  b4 text := '''md'', coalesce(s.data->''md'', ''[]''::jsonb), ''vh'', coalesce(s.data->>''vh'', '''')));';
begin
  if position('''vh''' in tc) = 0 then
    if position(a1 in tc) = 0 then raise exception 'techs_clean pattern missing'; end if;
    execute replace(tc, a1, b1);
  end if;
  if position('''vh''' in sg) = 0 then
    if position(a2 in sg) = 0 then raise exception 'svc_guard pattern missing'; end if;
    execute replace(sg, a2, b2);
  end if;
  if position('''vh''' in sd) = 0 then
    if position(a3 in sd) = 0 or position(a4 in sd) = 0 then raise exception 'sv_dispatch pattern missing'; end if;
    execute replace(replace(sd, a3, b3), a4, b4);
  end if;
end $m$;

drop function if exists public.tc_list(numeric, numeric, text);
create or replace function public.tc_list(p_la numeric, p_lo numeric, p_k text, p_vh text default '') returns jsonb
language plpgsql stable security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null or p_la is null or p_lo is null then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(x.j order by x.d) from (
    select public.km(p_la, p_lo, (t.data->>'la')::numeric, (t.data->>'lo')::numeric) as d,
      jsonb_build_object('id', t.id, 'u', t.data->>'u', 'n', t.data->>'n', 'pic', coalesce(t.data->>'pic', ''), 'ks', t.data->'ks',
        'vh', coalesce(t.data->'vh', '[]'::jsonb), 'bio', coalesce(t.data->>'bio', ''),
        'rt', coalesce(t.data->'rt', '{"n":0,"s":0}'::jsonb), 'jobs', coalesce(t.data->'jobs', '0'::jsonb),
        'km', round(public.km(p_la, p_lo, (t.data->>'la')::numeric, (t.data->>'lo')::numeric), 1)) as j
    from public.techs t
    where public.ji(t.data->'ok') = 1 and public.ji(t.data->'on') = 1 and t.data->>'u' is distinct from me
      and (t.data->>'la') ~ '^-?[0-9]+(\.[0-9]+)?$' and (t.data->>'lo') ~ '^-?[0-9]+(\.[0-9]+)?$'
      and (coalesce(p_k, '') = '' or coalesce(t.data->'ks', '[]'::jsonb) ? p_k)
      and (coalesce(p_vh, '') = '' or jsonb_array_length(coalesce(t.data->'vh', '[]'::jsonb)) = 0 or coalesce(t.data->'vh', '[]'::jsonb) ? p_vh)
  ) x where x.d <= coalesce((select (t2.data->>'rad')::numeric from public.techs t2 where t2.data->>'u' = x.j->>'u'), 10) limit 40), '[]'::jsonb);
end $f$;
revoke execute on function public.tc_list(numeric, numeric, text, text) from public, anon;
grant execute on function public.tc_list(numeric, numeric, text, text) to authenticated;

create or replace function public.sv_threads() returns jsonb
language plpgsql stable security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('sid', s.id, 'f', m.data->>'f', 't', left(coalesce(m.data->>'t', ''), 80), 'ts', (m.data->>'ts')::bigint)
      order by coalesce((m.data->>'ts')::bigint, (s.data->>'acc')::bigint, 0) desc)
    from public.svc s
    left join lateral (select data from public.sv_msgs where data->>'sid' = s.id order by (data->>'ts')::bigint desc limit 1) m on true
    where (s.data->>'u' = me or s.data->>'tech' = me) and s.data ? 'tech' and s.data->>'st' in ('prog', 'done')), '[]'::jsonb);
end $f$;
revoke execute on function public.sv_threads() from public, anon;
grant execute on function public.sv_threads() to authenticated;
