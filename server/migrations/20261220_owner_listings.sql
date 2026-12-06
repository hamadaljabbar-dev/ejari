-- NOT YET APPLIED (migration name owner_listings). Public profile: every active listing of one owner.
create or replace function public.market_by(p_u text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare now_ms bigint := (extract(epoch from now())*1000)::bigint;
begin
  if p_u is null or p_u !~ '^[0-9]{6,15}$' or public.is_banned_phone(p_u) then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(m.data order by (m.data->>'ts')::bigint desc) from (
    select data from public.market where data->>'u' = p_u and (data->>'ex')::bigint > now_ms and coalesce(data->>'hid','0') <> '1'
    order by (data->>'ts')::bigint desc limit 60) m), '[]'::jsonb);
end $f$;
create or replace function public.cars_by(p_u text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare now_ms bigint := (extract(epoch from now())*1000)::bigint;
begin
  if p_u is null or p_u !~ '^[0-9]{6,15}$' or public.is_banned_phone(p_u) then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(m.data order by (m.data->>'ts')::bigint desc) from (
    select data from public.cars where data->>'u' = p_u and (data->>'ex')::bigint > now_ms and coalesce(data->>'hid','0') <> '1'
    order by (data->>'ts')::bigint desc limit 60) m), '[]'::jsonb);
end $f$;
revoke execute on function public.market_by(text) from public;
revoke execute on function public.cars_by(text) from public;
grant execute on function public.market_by(text) to anon, authenticated;
grant execute on function public.cars_by(text) to anon, authenticated;
