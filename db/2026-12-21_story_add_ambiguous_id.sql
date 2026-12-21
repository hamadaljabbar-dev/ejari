-- story_add: qualify the listing id columns, the plpgsql variable "id" made them ambiguous
do $$
declare src text;
begin
  select pg_get_functiondef('public.story_add(text,text,text,text)'::regprocedure) into src;
  src := replace(src, 'from public.props where id = substr(lk, 3) and data', 'from public.props t where t.id = substr(lk, 3) and t.data');
  src := replace(src, 'public.ji(data->''ok'')', 'public.ji(t.data->''ok'')');
  src := replace(src, 'from public.market where id = substr(lk, 3) and data->>''u'' = me and data->>''st''', 'from public.market t where t.id = substr(lk, 3) and t.data->>''u'' = me and t.data->>''st''');
  src := replace(src, 'from public.cars where id = substr(lk, 3) and data->>''u'' = me and data->>''st''', 'from public.cars t where t.id = substr(lk, 3) and t.data->>''u'' = me and t.data->>''st''');
  if (length(src) - length(replace(src, 't.id = substr(lk, 3)', ''))) / length('t.id = substr(lk, 3)') <> 3 then raise exception 'pattern not found'; end if;
  execute src;
end $$;
