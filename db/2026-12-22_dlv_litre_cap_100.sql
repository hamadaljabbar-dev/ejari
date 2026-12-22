-- Items sold per litre (oil, water) may be ordered up to 100; everything else stays at 20.
do $$
declare src text; o1 text; n1 text; o2 text; n2 text;
begin
  select pg_get_functiondef(p.oid) into src from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname = 'dlv_order';
  o1 := 'coalesce(el->>''q'', '''') !~ ''^[0-9]{1,2}$''';
  n1 := 'coalesce(el->>''q'', '''') !~ ''^[0-9]{1,3}$''';
  o2 := E'if q not between 1 and 20 then raise exception ''bad_quantity''; end if;\n    prod := (pv.data->''pr'')->idx;\n    if prod is null then raise exception ''bad_items''; end if;';
  n2 := E'prod := (pv.data->''pr'')->idx;\n    if prod is null then raise exception ''bad_items''; end if;\n    if q not between 1 and (case when coalesce(prod->>''u'', '''') like ''%لتر%'' then 100 else 20 end) then raise exception ''bad_quantity''; end if;';
  if strpos(src, o1) = 0 or strpos(src, o2) = 0 then raise exception 'dlv_order pattern not found'; end if;
  execute replace(replace(src, o1, n1), o2, n2);
end $$;
