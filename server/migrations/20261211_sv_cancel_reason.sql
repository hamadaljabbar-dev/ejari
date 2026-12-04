-- DRAFT (not applied). Customer cancel reason on service requests: svc.data.cr in (found, price, slow, mistake, other), set only together with st='cx'.
do $m$
declare g text := pg_get_functiondef('public.svc_guard()'::regprocedure);
  a text := 'old.data || jsonb_build_object(''st'', case when new.data->>''st''=''cx'' then ''cx'' else old.data->>''st'' end)';
  b text := 'jsonb_strip_nulls(old.data || jsonb_build_object(''st'', case when new.data->>''st''=''cx'' then ''cx'' else old.data->>''st'' end, ''cr'', case when new.data->>''st''=''cx'' and new.data->>''cr'' in (''found'',''price'',''slow'',''mistake'',''other'') then new.data->>''cr'' else old.data->>''cr'' end))';
begin
  if position('''cr''' in g) = 0 then
    if position(a in g) = 0 then raise exception 'svc_guard pattern missing'; end if;
    execute replace(g, a, b);
  end if;
end $m$;
