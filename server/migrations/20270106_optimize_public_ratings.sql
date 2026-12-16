-- Match public ratings through the listing primary key, not a JSON expression.
create index if not exists ratings_pid_id_idx
  on public.ratings ((data->>'pid'), id);

create or replace function public.public_ratings_list(p_offset integer default 0, p_limit integer default 1000)
returns table(id text, data jsonb, updated_at timestamptz)
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select (r.data->>'pid') || ':' || row_number() over (order by r.data->>'pid', r.id)::text,
         jsonb_strip_nulls(jsonb_build_object(
           'pid', r.data->'pid',
           's', case when r.data->>'s' ~ '^[1-5]$' then (r.data->>'s')::int end,
           't', nullif(left(r.data->>'t', 500), ''),
           'u', case when r.data->>'u' = public.my_phone() then r.data->>'u' end
         )),
         r.updated_at
  from public.ratings r
  join public.props_public p on p.id = r.data->>'pid'
  order by r.data->>'pid', r.id
  offset greatest(coalesce(p_offset, 0), 0)
  limit least(greatest(coalesce(p_limit, 1000), 1), 1000);
$$;
