-- Apply separately after jobs_add is available. No changes to existing listings.
begin;
create or replace function public.jobs_add_card(p jsonb, p_theme text, p_cover text)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  uid uuid := auth.uid();
  result jsonb;
  path text;
begin
  if uid is null then return jsonb_build_object('err','auth'); end if;
  if p_theme is null or p_theme not in ('gold','sea','plum') or p_cover is null then
    return jsonb_build_object('err','design');
  end if;
  if p_cover <> '' then
    path := regexp_replace(p_cover, '^https://(media[.]ejari[.]site/|ekwbasxspwqynfelyhkr[.]supabase[.]co/storage/v1/object/public/media/)', '');
    if path = p_cover or path !~ ('^' || uid::text || '/job-[0-9a-f-]{36}[.]jpg$') then
      return jsonb_build_object('err','cover');
    end if;
  end if;
  -- Preserve the normal job validation, posting cap and ban checks.
  result := public.jobs_add(p - 'theme' - 'cover');
  if result->>'ok' = '1' then
    update public.jobs set data = data || jsonb_build_object('theme',p_theme,'cover',p_cover)
      where id = result->>'id' and data->>'u' = public.my_phone();
    if not found then raise exception 'job card could not be saved'; end if;
  end if;
  return result;
end $fn$;
revoke all on function public.jobs_add_card(jsonb,text,text) from public, anon;
grant execute on function public.jobs_add_card(jsonb,text,text) to authenticated;
commit;
