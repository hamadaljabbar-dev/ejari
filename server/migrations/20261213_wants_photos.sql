-- DRAFT (not applied). Example photos (max 3, optional) on housing requests: wants.data.ph = [public URL in the "media" bucket].
-- wants_clean keeps only URLs under this project's media bucket (<= 300 chars, max 3). A photo change makes the request go back to review
-- (wants_guard compares wants_clean output), so staff see the photos before publishing. Upload uses the existing media_insert policy (own uid folder).
do $m$
declare c text := pg_get_functiondef('public.wants_clean(jsonb)'::regprocedure);
  a text := '''note'', left(coalesce(d->>''note'',''''), 200),';
  b text := '''note'', left(coalesce(d->>''note'',''''), 200),
    ''ph'',   coalesce((select jsonb_agg(u) from (select x as u from jsonb_array_elements_text(case when jsonb_typeof(d->''ph'') = ''array'' then d->''ph'' else ''[]''::jsonb end) x where x like ''https://ekwbasxspwqynfelyhkr.supabase.co/storage/v1/object/public/media/%'' and length(x) <= 300 limit 3) s), ''[]''::jsonb),';
begin
  if position('''ph''' in c) = 0 then
    if position(a in c) = 0 then raise exception 'wants_clean pattern missing'; end if;
    execute replace(c, a, b);
  end if;
end $m$;
