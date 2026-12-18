-- 24h cards: WhatsApp (wa), up to 3 photos (im, own media hosts only) and a delivery flag (dv). Not applied to production.
-- m24_clean: wa ('07xxxxxxxxx' or ''), dv (0/1), im (at most 3 https URLs from media.ejari.site or the project's public media storage).
-- m24_guard: changing the photos sends an approved place back to review (like name, category, phone and location); wa and dv edit freely.

create or replace function public.m24_clean(d jsonb) returns jsonb
language plpgsql immutable set search_path to 'public' as $f$
declare la numeric; lo numeric; im jsonb := '[]'::jsonb; u text;
begin
  la := case when coalesce(d->>'la','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'la')::numeric end;
  lo := case when coalesce(d->>'lo','') ~ '^-?[0-9]+(\.[0-9]+)?$' then (d->>'lo')::numeric end;
  if la is null or lo is null or la not between 28 and 38 or lo not between 38 and 49 then la := null; lo := null; end if;
  if jsonb_typeof(d->'im') = 'array' then
    for u in select jsonb_array_elements_text(d->'im') loop
      if u ~ '^https://(media\.ejari\.site/|ekwbasxspwqynfelyhkr\.supabase\.co/storage/v1/object/public/media/)[A-Za-z0-9_./%-]{1,200}$' and jsonb_array_length(im) < 3 then
        im := im || to_jsonb(u);
      end if;
    end loop;
  end if;
  return jsonb_build_object('n', left(trim(coalesce(d->>'n','')), 60),
    'c', case when d->>'c' in ('ph','sm','rs','bk','fu','cr','hl','ot') then d->>'c' when d->>'c' = 'fd' then 'rs' else 'ot' end,
    'ph', case when coalesce(d->>'ph','') ~ '^07[0-9]{9}$' then d->>'ph' else '' end,
    'wa', case when coalesce(d->>'wa','') ~ '^07[0-9]{9}$' then d->>'wa' else '' end,
    'dv', case when public.ji(d->'dv') = 1 then 1 else 0 end,
    'im', im, 'la', la, 'lo', lo);
end $f$;
revoke all on function public.m24_clean(jsonb) from public, anon, authenticated;

create or replace function public.m24_guard() returns trigger
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); c jsonb; big boolean;
begin
  if public.is_service() or public.is_staff() or coalesce(current_setting('ejari.rpc', true), '') = '1' then
    if public.ji(new.data->'ok') = 1 and (coalesce(new.data->>'ph','') = '' or new.data->'la' is null or jsonb_typeof(new.data->'la') <> 'number'
       or new.data->'lo' is null or jsonb_typeof(new.data->'lo') <> 'number') then return null; end if;
    new.updated_at := now(); return new;
  end if;
  if me is null then return null; end if;
  if tg_op = 'INSERT' then
    if new.id !~ '^m_[A-Za-z0-9_-]{1,40}$' then return null; end if;
    if (select count(*) from public.m24_places where data->>'u' = me) >= 5 then return null; end if;
    c := public.m24_clean(new.data);
    new.data := c || jsonb_build_object('id', new.id, 'u', me, 'ok', 0, 'pd', 1, 'rj', 0, 'rr', '', 'hd', 0, 'rc', 0,
                                        'ts', (extract(epoch from now())*1000)::bigint);
  else
    new.id := old.id;
    if (old.data->>'u') is distinct from me then return null; end if;
    c := public.m24_clean(new.data);
    big := (c->>'n') is distinct from (old.data->>'n') or (c->>'c') is distinct from (old.data->>'c')
        or (c->>'ph') is distinct from (old.data->>'ph') or (c->'la') is distinct from (old.data->'la') or (c->'lo') is distinct from (old.data->'lo')
        or (c->'im') is distinct from coalesce(old.data->'im', '[]'::jsonb);
    new.data := c || jsonb_build_object('id', old.id, 'u', old.data->>'u', 'hd', coalesce(old.data->'hd', '0'::jsonb),
                                        'rc', coalesce(old.data->'rc', '0'::jsonb), 'ts', coalesce(old.data->'ts', '0'::jsonb));
    if big or public.ji(old.data->'rj') = 1 then
      new.data := new.data || jsonb_build_object('ok', 0, 'pd', 1, 'rj', 0, 'rr', '');
    else
      new.data := new.data || jsonb_build_object('ok', coalesce(old.data->'ok', '0'::jsonb), 'pd', coalesce(old.data->'pd', '0'::jsonb),
                                                 'rj', coalesce(old.data->'rj', '0'::jsonb), 'rr', coalesce(old.data->'rr', '""'::jsonb));
    end if;
  end if;
  new.updated_at := now();
  return new;
end $f$;


