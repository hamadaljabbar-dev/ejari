-- 24-hour map: new categories. sm supermarket, rs restaurant, bk bakery (the old fd "restaurant and bakery" is read as rs). Applied to production.
create or replace function public.m24_clean(d jsonb) returns jsonb
language plpgsql immutable set search_path to 'public' as $f$
declare la numeric; lo numeric;
begin
  la := case when coalesce(d->>'la','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'la')::numeric end;
  lo := case when coalesce(d->>'lo','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'lo')::numeric end;
  if la is null or lo is null or la not between 28 and 38 or lo not between 38 and 49 then la := null; lo := null; end if;
  return jsonb_build_object('n', left(trim(coalesce(d->>'n','')), 60),
    'c', case when d->>'c' in ('ph','sm','rs','bk','fu','cr','hl','ot') then d->>'c' when d->>'c' = 'fd' then 'rs' else 'ot' end,
    'ph', case when coalesce(d->>'ph','') ~ '^07[0-9]{9}$' then d->>'ph' else '' end,
    'la', la, 'lo', lo);
end $f$;
revoke all on function public.m24_clean(jsonb) from public, anon, authenticated;
