-- NOT YET APPLIED (migration name story_viewers). Story owner (or staff) sees who viewed a story.
create or replace function public.story_viewers(p_id text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null then return '[]'::jsonb; end if;
  if not (public.is_staff() or exists (select 1 from public.stories s where s.id = p_id and s.data->>'u' = me)) then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('u', v.who, 'ts', v.ts) order by v.ts desc) from (select who, ts from public.story_seen where sid = p_id order by ts desc limit 200) v), '[]'::jsonb);
end $f$;
revoke execute on function public.story_viewers(text) from public, anon;
grant execute on function public.story_viewers(text) to authenticated;
