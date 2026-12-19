-- Lines: any logged-in user gets the phone of any active post (captain or rider), no approval step.
do $$ declare src text; o text := 'if pl.data->>''k'' = ''d'' or public.ji(pl.data->''sh'') = 1 then return pph; end if;'; begin
  src := pg_get_functiondef('public.ln_phone'::regproc);
  if position(o in src) = 0 then raise exception 'ln_phone shape changed'; end if;
  execute replace(src, o, 'return pph;');
end $$;
