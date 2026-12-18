-- Notifications for gaps: lines review, approval of techs / delivery providers / 24h places,
-- staff push for pending sign-ups and car/market/story reports, job hidden by staff, new rating.

-- 1) Lines: tell the owner when staff approve or reject
create or replace function public.ln_review(p_post text, p_act text, p_reason text default ''::text)
 returns void language plpgsql security definer set search_path to 'public' as $function$
declare tu text; nowms bigint := (extract(epoch from now())*1000)::bigint;
begin
  if not public.is_staff() then raise exception 'forbidden'; end if;
  if p_act = 'ok' then
    update public.ln_posts set data = data || '{"ok":1,"pd":0,"rj":0,"rr":""}'::jsonb where id = p_post;
  elsif p_act = 'rj' then
    if coalesce(trim(p_reason), '') = '' then raise exception 'reason'; end if;
    update public.ln_posts set data = data || jsonb_build_object('ok', 0, 'pd', 0, 'rj', 1, 'rr', left(trim(p_reason), 200)) where id = p_post;
  else raise exception 'bad_action'; end if;
  select u into tu from public.ln_priv where id = p_post;
  if tu is not null then
    perform set_config('ejari.rpc', '1', true);
    insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k', 'lnr', 'to', tu, 'from', 'support', 'pid', p_post,
      't', case when p_act = 'ok' then 'y' else left(trim(p_reason), 60) end, 'ts', nowms));
    perform set_config('ejari.rpc', '', true);
  end if;
end $function$;

-- 2) Techs / delivery providers / 24h places: staff push when waiting, owner notice on decision
create or replace function public.review_notify_tg()
 returns trigger language plpgsql security definer set search_path to 'public' as $function$
declare k text; lbl text; who text := new.data->>'u'; nowms bigint := (extract(epoch from now())*1000)::bigint;
begin
  k := case tg_table_name when 'techs' then 'tkr' when 'dlv_providers' then 'dpr' else 'm2r' end;
  lbl := case tg_table_name when 'techs' then 'فني' when 'dlv_providers' then 'مزود توصيل' else 'مكان 24 ساعة' end;
  if public.ji(new.data->'pd') = 1 and (tg_op = 'INSERT' or public.ji(old.data->'pd') <> 1) then
    perform public.push_fire(jsonb_build_object('staff', true, 'k', 'pend', 't', lbl || ': ' || left(coalesce(new.data->>'n', ''), 50)));
  elsif tg_op = 'UPDATE' and public.ji(old.data->'pd') = 1 and public.ji(new.data->'pd') = 0 and coalesce(who, '') ~ '^[0-9]{11}$'
        and (public.ji(new.data->'ok') = 1 or public.ji(new.data->'rj') = 1) then
    perform set_config('ejari.rpc', '1', true);
    insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k', k, 'to', who, 'from', 'support',
      't', case when public.ji(new.data->'ok') = 1 then 'y' else left(coalesce(nullif(new.data->>'rr', ''), 'n'), 60) end, 'ts', nowms));
    perform set_config('ejari.rpc', '', true);
  end if;
  return null;
end $function$;
drop trigger if exists review_notify on public.techs;
create trigger review_notify after insert or update on public.techs for each row execute function public.review_notify_tg();
drop trigger if exists review_notify on public.dlv_providers;
create trigger review_notify after insert or update on public.dlv_providers for each row execute function public.review_notify_tg();
drop trigger if exists review_notify on public.m24_places;
create trigger review_notify after insert or update on public.m24_places for each row execute function public.review_notify_tg();

-- 3) Reports on cars / market / stories reach staff (once per reporter)
create or replace function public.cars_report(p_id text)
 returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare me text := public.my_phone(); n int; c int; r record;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  insert into public.cars_rp(cid, who, ts) select p_id, me, (extract(epoch from now())*1000)::bigint where exists (select 1 from public.cars where id = p_id) on conflict do nothing;
  get diagnostics c = row_count;
  select count(*) into n from public.cars_rp where cid = p_id;
  if n >= 3 then update public.cars set data = data || '{"hid":1}'::jsonb where id = p_id; end if;
  if c > 0 then select data into r from public.cars where id = p_id;
    perform public.push_fire(jsonb_build_object('staff', true, 'k', 'rep', 't', 'سيارة — ' || left(coalesce(r.data->>'mk', '') || ' ' || coalesce(r.data->>'md', ''), 50) || ' (' || n || ')')); end if;
  return jsonb_build_object('ok', 1);
end $function$;

create or replace function public.market_report(p_id text)
 returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare me text := public.my_phone(); n int; c int; r record;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  insert into public.market_rp(mid, who, ts) select p_id, me, (extract(epoch from now())*1000)::bigint where exists (select 1 from public.market where id = p_id) on conflict do nothing;
  get diagnostics c = row_count;
  select count(*) into n from public.market_rp where mid = p_id;
  if n >= 3 then update public.market set data = data || '{"hid":1}'::jsonb where id = p_id; end if;
  if c > 0 then select data into r from public.market where id = p_id;
    perform public.push_fire(jsonb_build_object('staff', true, 'k', 'rep', 't', 'سوق الجمعة — ' || left(coalesce(r.data->>'t', ''), 50) || ' (' || n || ')')); end if;
  return jsonb_build_object('ok', 1);
end $function$;

create or replace function public.story_report(p_id text)
 returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare me text := public.my_phone(); n int; c int;
begin
  if me is null then return jsonb_build_object('err', 'auth'); end if;
  insert into public.story_rp(sid, who, ts) select p_id, me, (extract(epoch from now())*1000)::bigint
    where exists (select 1 from public.stories where id = p_id) on conflict do nothing;
  get diagnostics c = row_count;
  select count(*) into n from public.story_rp where sid = p_id;
  if n >= 3 then update public.stories set data = data || '{"hid":1}'::jsonb where id = p_id; end if;
  if c > 0 then perform public.push_fire(jsonb_build_object('staff', true, 'k', 'rep', 't', 'ستوري (' || n || ' بلاغ)')); end if;
  return jsonb_build_object('ok', 1);
end $function$;

-- 4) Job hidden by staff: tell the owner
create or replace function public.jobs_set(p_id text, p_act text)
 returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare me text := public.my_phone(); now_ms bigint := (extract(epoch from now())*1000)::bigint; r record;
begin
  if me is null then return jsonb_build_object('err','auth'); end if;
  select * into r from public.jobs where id = p_id and (data->>'u' = me or public.is_staff());
  if not found then return jsonb_build_object('err','gone'); end if;
  if p_act = 'close' then update public.jobs set data = data || '{"st":"c"}'::jsonb where id = p_id;
  elsif p_act = 'open' then update public.jobs set data = data || jsonb_build_object('st','a','ex',now_ms + 30::bigint*86400000) where id = p_id;
  elsif p_act = 'del' then delete from public.job_apps where jid = p_id; delete from public.jobs where id = p_id;
  elsif p_act in ('hide','unhide') and public.is_staff() then
    update public.jobs set data = data || jsonb_build_object('hid', case when p_act = 'hide' then 1 else 0 end) where id = p_id;
    if p_act = 'hide' and coalesce(r.data->>'u','') <> me then
      perform set_config('ejari.rpc', '1', true);
      insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k','jh','to',r.data->>'u','from','support','t',left(r.data->>'t',60),'ts',now_ms));
      perform set_config('ejari.rpc', '', true);
    end if;
  else return jsonb_build_object('err','bad'); end if;
  return jsonb_build_object('ok',1);
end $function$;

-- 5) New rating on a property: tell its owner
create or replace function public.rating_notify_tg()
 returns trigger language plpgsql security definer set search_path to 'public' as $function$
declare own text; ttl text; s int;
begin
  select data->>'owner', data->>'title' into own, ttl from public.props where data->>'id' = new.data->>'pid';
  if own is null or own = coalesce(new.data->>'u', '') or own !~ '^[0-9]{11}$' then return null; end if;
  begin s := (new.data->>'s')::int; exception when others then s := null; end;
  if s is null or s < 1 or s > 5 then return null; end if;
  perform set_config('ejari.rpc', '1', true);
  insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k','rt','to',own,'from',coalesce(new.data->>'u',''),
    'pid',new.data->>'pid','t',left(s || '★ · ' || coalesce(ttl,''),60),'ts',(extract(epoch from now())*1000)::bigint));
  perform set_config('ejari.rpc', '', true);
  return null;
end $function$;
drop trigger if exists rating_notify on public.ratings;
create trigger rating_notify after insert on public.ratings for each row execute function public.rating_notify_tg();
