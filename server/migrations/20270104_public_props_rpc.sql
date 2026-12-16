-- Provide the existing public listing view through a bounded function so
-- anonymous clients do not need SELECT on profiles for the view's helper.
create or replace function public.public_props_list(
  p_offset integer default 0,
  p_limit integer default 1000,
  p_since timestamptz default null
)
returns table(id text, data jsonb, updated_at timestamptz)
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select v.id, v.data, v.updated_at
  from public.props_public v
  where p_since is null or v.updated_at >= p_since
  order by v.updated_at asc, v.id asc
  offset greatest(coalesce(p_offset, 0), 0)
  limit least(greatest(coalesce(p_limit, 1000), 1), 1000);
$$;

revoke all on function public.public_props_list(integer, integer, timestamptz) from public;
grant execute on function public.public_props_list(integer, integer, timestamptz) to anon, authenticated;
