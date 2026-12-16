-- Expose only the fields needed to identify approved public listing owners.
-- The public clients must never receive the raw profiles.data document.
create or replace function public.public_profiles_list(p_offset integer default 0, p_limit integer default 1000)
returns table(id uuid, phone text, data jsonb, updated_at timestamptz)
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select p.id,
         p.phone,
         jsonb_strip_nulls(jsonb_build_object(
           'phone', p.phone,
           'un', nullif(left(p.data->>'un', 40), ''),
           'name', nullif(left(p.data->>'name', 80), ''),
           'photo', case when p.data->>'photo' ~ '^https://[^[:space:]"<>]+$' then p.data->>'photo' end,
           'vf', case when public.ji(p.data->'vf') = 1 then 1 else null end
         )),
         p.updated_at
  from public.profiles p
  where public.ji(p.data->'ban') = 0
    and exists (
      select 1 from public.props a
      where a.data->>'owner' = p.phone
        and public.ji(a.data->'ok') = 1
        and public.ji(a.data->'pd') <> 1
    )
  order by p.id
  offset greatest(coalesce(p_offset, 0), 0)
  limit least(greatest(coalesce(p_limit, 1000), 1), 1000);
$$;

revoke all on function public.public_profiles_list(integer, integer) from public;
grant execute on function public.public_profiles_list(integer, integer) to anon, authenticated;
