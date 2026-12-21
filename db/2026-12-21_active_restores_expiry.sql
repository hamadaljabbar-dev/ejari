-- "active" after "sold" restores the listing's original 10-day life (ts + 10d), at least 1 day from now.
do $$
declare t text; f text; src text; o text; n text;
begin
  foreach t in array array['cars','market'] loop
    f := t || '_set';
    select pg_get_functiondef(p.oid) into src from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname = f;
    o := 'greatest((data->>''ex'')::bigint, now_ms + 86400000)';
    n := 'greatest((data->>''ex'')::bigint, (data->>''ts'')::bigint + 864000000, now_ms + 86400000)';
    if strpos(src, o) = 0 then raise exception '% pattern not found', f; end if;
    execute replace(src, o, n);
  end loop;
end $$;
