-- Saved searches: also honour "min price" (min) and "minimum area" (sz) when matching a newly published ad.
-- Same semantics as the client (flt()/ssMatch): a missing price/size on the ad counts as 0.
-- Old saved searches without these keys keep matching exactly as before.
create or replace function public.ss_match_tg() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
declare
  d jsonb := new.data;
  t text := coalesce(d->>'t','');
  tt text; pp text; pr numeric; sz numeric; gv text; r record;
  ts bigint := (extract(epoch from now())*1000)::bigint;
begin
  if public.ji(d->'ok') <> 1 or public.ji(d->'pd') = 1 then return null; end if;
  if tg_op = 'UPDATE' and public.ji(old.data->'ok') = 1 then return null; end if; -- only on the moment it becomes published
  tt := case t when 'housesale' then 'house' when 'aptsale' then 'apt' when 'farmrent' then 'farm' else t end;
  pp := coalesce(nullif(d->>'pp',''), case when t in ('housesale','aptsale','farm','land','complex') then 'sale' else 'rent' end);
  pr := case when coalesce(d->>'price','') ~ '^[0-9]+(\.[0-9]+)?$' then (d->>'price')::numeric end;
  sz := case when coalesce(d->>'size','') ~ '^[0-9]+(\.[0-9]+)?$' then (d->>'size')::numeric end;
  gv := coalesce(nullif(d->>'gov',''), 'كركوك');
  for r in
    select distinct on (s.data->>'u') s.id as sid, s.data->>'u' as u, s.data->>'name' as nm
    from public.searches s
    join public.profiles pf on pf.phone = s.data->>'u' and public.ji(pf.data->'ban') = 0
    where s.data->>'u' <> coalesce(d->>'owner','')
      and public.ji(s.data->'off') = 0
      and (coalesce(s.data->>'ft','') = ''
           or (s.data->>'ft' in ('rent','sale') and s.data->>'ft' = pp)
           or (s.data->>'ft' not in ('rent','sale') and s.data->>'ft' = tt))
      and (coalesce(s.data->>'g','') in ('','*') or s.data->>'g' = gv)
      and (coalesce(s.data->>'c','') = '' or s.data->>'c' = d->>'city')
      and (coalesce(s.data->>'max','') !~ '^[0-9]+(\.[0-9]+)?$' or pr is null or pr <= (s.data->>'max')::numeric)
      and (coalesce(s.data->>'min','') !~ '^[0-9]+(\.[0-9]+)?$' or coalesce(pr,0) >= (s.data->>'min')::numeric)
      and (coalesce(s.data->>'sz','') !~ '^[0-9]+(\.[0-9]+)?$' or coalesce(sz,0) >= (s.data->>'sz')::numeric)
      and (coalesce(s.data->>'pt','') = '' or s.data->>'pt' = d->>'pt')
      and (coalesce(s.data->>'wa','') = '' or s.data->>'wa' = d->>'wa')
      and (coalesce(s.data->>'el','') = '' or s.data->>'el' = d->>'el')
      and (coalesce(s.data->>'sd','') = '' or s.data->>'sd' = d->>'sd')
      and not exists (select 1 from public.ss_sent x where x.pid = new.id and x.u = s.data->>'u')
    order by s.data->>'u', s.id
  loop
    insert into public.ss_sent(pid, u, sid) values (new.id, r.u, r.sid) on conflict do nothing;
    if found then
      insert into public.notifs(id, data) values (gen_random_uuid()::text,
        jsonb_build_object('k','ss','to',r.u,'from','support','pid',coalesce(d->>'id',new.id),'t',left(coalesce(r.nm,''),60),'ts',ts));
    end if;
  end loop;
  return null;
end $function$;
