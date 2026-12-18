-- Lines v2: the captain or the person types the contact number in the form (not the account number), the pickup point (la/lo) is required,
-- and posts go live at once (no review); staff can still reject (ln_review) and a rejected post stays rejected after edits. Not applied to production.

create or replace function public.ln_clean(p jsonb) returns jsonb
language plpgsql immutable set search_path to 'public' as $f$
declare k text := p->>'k'; fa text := left(trim(coalesce(p->>'fa','')), 40); tt text := left(trim(coalesce(p->>'to','')), 60);
  hf text := p->>'hf'; ht text := coalesce(p->>'ht',''); dy jsonb; raw jsonb := case when jsonb_typeof(p->'dy') = 'array' then p->'dy' else '[]'::jsonb end;
  st int := 0; pr int := 0; sh int := 1; ph text := trim(coalesce(p->>'ph','')); la numeric; lo numeric;
begin
  if k is null or k not in ('d','s') then raise exception 'bad_kind'; end if;
  if fa = '' or tt = '' then raise exception 'bad_route'; end if;
  if ph !~ '^07[0-9]{9}$' then raise exception 'bad_phone'; end if;
  la := case when coalesce(p->>'la','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (p->>'la')::numeric end;
  lo := case when coalesce(p->>'lo','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (p->>'lo')::numeric end;
  if la is null or lo is null or la not between 28 and 38 or lo not between 38 and 49 then raise exception 'bad_loc'; end if;
  if hf is null or hf !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then raise exception 'bad_time'; end if;
  if ht <> '' and ht !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then raise exception 'bad_time'; end if;
  if exists (select 1 from jsonb_array_elements_text(raw) x where x !~ '^[0-6]$') then raise exception 'bad_days'; end if;
  select coalesce(jsonb_agg(d order by d), '[]'::jsonb) into dy from (select distinct x::int d from jsonb_array_elements_text(raw) x) s;
  if jsonb_array_length(dy) not between 1 and 7 then raise exception 'bad_days'; end if;
  if k = 'd' then
    if coalesce(p->>'st','') !~ '^[1-8]$' then raise exception 'bad_seats'; end if;
    st := (p->>'st')::int;
    if coalesce(p->>'pr','0') !~ '^[0-9]{1,7}$' or coalesce(p->>'pr','0')::int > 1000000 then raise exception 'bad_price'; end if;
    pr := coalesce(p->>'pr','0')::int;
  else
    sh := case when public.ji(p->'sh') = 1 then 1 else 0 end;
  end if;
  return jsonb_build_object('k', k, 'fa', fa, 'to', tt, 'hf', hf, 'ht', ht, 'dy', dy, 'st', st, 'pr', pr, 'sh', sh, 'ph', ph, 'la', round(la, 5), 'lo', round(lo, 5));
end $f$;

create or replace function public.ln_save(p jsonb) returns text
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); pid text := p->>'id'; c jsonb; own text; old public.ln_posts%rowtype;
  nowms bigint := (extract(epoch from now())*1000)::bigint; hasph text;
begin
  if me is null then raise exception 'login'; end if;
  if pid is null or pid !~ '^l_[A-Za-z0-9_-]{4,40}$' then raise exception 'bad_id'; end if;
  c := public.ln_clean(p);
  select u into own from public.ln_priv where id = pid;
  if own is not null and own <> me then raise exception 'forbidden'; end if;
  hasph := case when c->>'k' = 'd' then c->>'ph' else '' end;
  if own is null then
    if (select count(*) from public.ln_priv where u = me) >= 3 then raise exception 'limit'; end if;
    insert into public.ln_posts(id, data) values (pid, (c - 'ph') || jsonb_build_object('id', pid, 'ph', hasph, 'ok', 1, 'pd', 0, 'rj', 0, 'rr', '', 'ts', nowms, 'ex', nowms + 2592000000));
    insert into public.ln_priv(id, u, ph) values (pid, me, c->>'ph');
  else
    select * into old from public.ln_posts where id = pid for update;
    if old.data->>'k' <> c->>'k' then raise exception 'bad_kind'; end if;
    update public.ln_posts set data = old.data || (c - 'ph') || jsonb_build_object('ph', hasph)
      || case when public.ji(old.data->'rj') = 1 then '{}'::jsonb else '{"ok":1,"pd":0}'::jsonb end where id = pid;
    update public.ln_priv set ph = c->>'ph' where id = pid;
  end if;
  return pid;
end $f$;
