-- 24-hour places map (phase 2a): "this place is closed" reports and admin review. Applied to production (m24_reports, m24_report, m24_review); table grants revoked from anon and authenticated, anon execute revoked.
-- m24_reports (pid, u) has RLS on and no policy: nobody reads or writes it directly, only the RPCs below.
--   m24_report(place): any signed-in user except the owner; one report per person and place. Three distinct reporters hide the place
--     (hd = 1) and notify the owner once ('m24h', via the transaction-local flag ejari.rpc that notifs_guard accepts).
--   m24_review(place, 'keep'|'remove'): staff only. keep un-hides and clears the reports; remove rejects the place.
create table if not exists public.m24_reports (pid text not null, u text not null, ts timestamptz default now(), primary key (pid, u));
alter table public.m24_reports enable row level security;

create or replace function public.m24_report(p_place text) returns int
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); pl public.m24_places%rowtype; cnt int; ts bigint := (extract(epoch from now())*1000)::bigint;
begin
  if me is null then raise exception 'login'; end if;
  select * into pl from public.m24_places where id = p_place for update;
  if not found or public.ji(pl.data->'ok') <> 1 then raise exception 'not_found'; end if;
  if pl.data->>'u' = me then raise exception 'own_place'; end if;
  insert into public.m24_reports(pid, u) values (p_place, me) on conflict do nothing;
  select count(*)::int into cnt from public.m24_reports where pid = p_place;
  perform set_config('ejari.rpc', '1', true);
  update public.m24_places set data = data || jsonb_build_object('rc', cnt) where id = p_place;
  if cnt >= 3 and public.ji(pl.data->'hd') = 0 then
    update public.m24_places set data = data || '{"hd":1}'::jsonb where id = p_place;
    insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k', 'm24h', 'to', pl.data->>'u', 'from', 'support', 'pid', p_place, 'ts', ts));
  end if;
  perform set_config('ejari.rpc', '', true);
  return cnt;
end $f$;

create or replace function public.m24_review(p_place text, p_act text) returns void
language plpgsql security definer set search_path to 'public' as $f$
begin
  if not public.is_staff() then raise exception 'forbidden'; end if;
  if p_act not in ('keep', 'remove') then raise exception 'bad_action'; end if;
  perform set_config('ejari.rpc', '1', true);
  if p_act = 'keep' then
    update public.m24_places set data = data || '{"hd":0,"rc":0}'::jsonb where id = p_place;
  else
    update public.m24_places set data = data || '{"ok":0,"pd":0,"rj":1,"hd":0,"rc":0,"rr":"تم إلغاء المكان بعد بلاغات إنه مسكّر"}'::jsonb where id = p_place;
  end if;
  perform set_config('ejari.rpc', '', true);
  delete from public.m24_reports where pid = p_place;
end $f$;

revoke all on function public.m24_report(text) from public;
revoke all on function public.m24_review(text, text) from public;
grant execute on function public.m24_report(text) to authenticated;
grant execute on function public.m24_review(text, text) to authenticated;
revoke execute on function public.m24_report(text), public.m24_review(text, text) from anon;
revoke all on public.m24_reports from anon, authenticated;
