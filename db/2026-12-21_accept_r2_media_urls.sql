-- Accept Cloudflare R2 media URLs (https://media.ejari.site/...) alongside Supabase Storage
-- in story_add, market_add, cars_add and wants_clean. Only the URL check changes.
do $$
declare f text; src text;
begin
  foreach f in array array['public.story_add(text,text,text,text)','public.market_add(jsonb)','public.cars_add(jsonb)'] loop
    select pg_get_functiondef(f::regprocedure) into src;
    src := replace(src, '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/media/[A-Za-z0-9._/-]{3,200}$',
                        '^https://(media\.ejari\.site/|[a-z0-9]+\.supabase\.co/storage/v1/object/public/media/)[A-Za-z0-9._/-]{3,200}$');
    if strpos(src, 'media\.ejari\.site/') = 0 then raise exception 'pattern not found in %', f; end if;
    execute src;
  end loop;
  select pg_get_functiondef(p.oid) into src from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='wants_clean';
  src := replace(src, $q$where x like 'https://ekwbasxspwqynfelyhkr.supabase.co/storage/v1/object/public/media/%' and$q$,
                      $q$where (x like 'https://ekwbasxspwqynfelyhkr.supabase.co/storage/v1/object/public/media/%' or x like 'https://media.ejari.site/%') and$q$);
  if strpos(src, 'media.ejari.site/%') = 0 then raise exception 'pattern not found in wants_clean'; end if;
  execute src;
end $$;
