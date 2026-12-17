-- Scale hardening (not applied to production): missing indexes for RLS/query columns, the AI answer cache, and daily retention of old rows.
-- [indexes]
-- Indexes on the jsonb paths that RLS policies and client queries filter by (tables are small today; these keep them fast when they grow).
create index if not exists activity_p on public.activity ((data->>'p'));
create index if not exists apps_u on public.apps ((data->>'u'));
create index if not exists apps_lo on public.apps ((data->>'lo'));
create index if not exists m24_places_u on public.m24_places ((data->>'u'));
create index if not exists ratings_u on public.ratings ((data->>'u'));
create index if not exists reads_by on public.reads ((data->>'by'));
create index if not exists reads_to on public.reads ((data->>'to'));
create index if not exists reports_by on public.reports ((data->>'by'));
create index if not exists searches_u on public.searches ((data->>'u'));
create index if not exists svc_u on public.svc ((data->>'u'));
create index if not exists svc_tech on public.svc ((data->>'tech'));
create index if not exists techs_u on public.techs ((data->>'u'));
create index if not exists wants_u on public.wants ((data->>'u'));
create index if not exists props_pv on public.props ((data->>'pv'));
create index if not exists dms_f on public.dms ((data->>'f'));
-- [/indexes]

-- Cache of AI listing descriptions (best effort; the function works without it). Service role only.
create table if not exists public.ai_cache (k text primary key, v text not null, ts timestamptz not null default now());
alter table public.ai_cache enable row level security;
revoke all on public.ai_cache from anon, authenticated;

-- Retention: remove old temporary rows every day.
create or replace function public.gc_old() returns void
language plpgsql security definer set search_path to 'public' as $f$
begin
  delete from public.errlog where ts < now() - interval '30 days';
  delete from public.login_fail where at < now() - interval '7 days';
  delete from public.notifs where created_at < now() - interval '60 days';
  delete from public.logs where created_at < now() - interval '180 days';
  delete from public.promo_try where at < now() - interval '30 days';
  delete from public.track_seen where day < current_date - 60;
  delete from public.ai_usage where case when id ~ '\|[0-9]{4}-[0-9]{2}-[0-9]{2}\|' then split_part(id, '|', 2)::date end < current_date - 14;
  delete from public.ai_cache where ts < now() - interval '30 days';
end $f$;
revoke all on function public.gc_old() from public, anon, authenticated;
select cron.schedule('ejari-gc', '40 3 * * *', 'select public.gc_old()');
