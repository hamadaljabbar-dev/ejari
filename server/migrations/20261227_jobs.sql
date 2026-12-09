-- 2026-12-27 DRAFT (NOT APPLIED, awaiting approval): "وظّفني" job board.
-- Employers publish job posts (free, max 5 active per user, 30 days). Job seekers apply with a form + optional CV (PDF/JPG/PNG up to 5 MB).
-- The employer sees applicants only for their own jobs and can download an Excel/CSV of them and the CVs. Phones stay visible as everywhere else.
-- Security model as the rest: RLS on, NO policies on the tables, RPC only. CVs live in a PRIVATE bucket "cvs" (path: <auth uid>/<file>),
-- readable only by the applicant, the employer of the job the CV was sent to, and staff.

create table if not exists public.jobs     (id text primary key, data jsonb not null, created_at timestamptz default now());
create table if not exists public.job_apps (id text primary key, jid text not null, phone text not null, data jsonb not null, created_at timestamptz default now(), unique (jid, phone));
alter table public.jobs enable row level security;
alter table public.job_apps enable row level security;
create index if not exists jobs_u   on public.jobs ((data->>'u'));
create index if not exists jobs_ts  on public.jobs (((data->>'ts')::bigint) desc);
create index if not exists job_apps_jid on public.job_apps (jid);
create index if not exists job_apps_phone on public.job_apps (phone);

-- ---------- private CV bucket ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('cvs', 'cvs', false, 5242880, array['application/pdf','image/jpeg','image/png'])
on conflict (id) do nothing;

create or replace function public.cv_ok(n text) returns boolean language sql stable security definer set search_path to 'public' as $f$
  select exists (select 1 from public.job_apps a join public.jobs j on j.id = a.jid where a.data->>'cv' = n and j.data->>'u' = public.my_phone())
$f$;
revoke all on function public.cv_ok(text) from public, anon;
grant execute on function public.cv_ok(text) to authenticated;

create policy cvs_ins on storage.objects for insert to authenticated
  with check (bucket_id = 'cvs' and (storage.foldername(name))[1] = auth.uid()::text and public.my_phone() is not null);
create policy cvs_sel on storage.objects for select to authenticated
  using (bucket_id = 'cvs' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff() or public.cv_ok(name)));
create policy cvs_del on storage.objects for delete to authenticated
  using (bucket_id = 'cvs' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_staff() or public.cv_ok(name)));

-- ---------- jobs ----------
create or replace function public.jobs_add(p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); id text := gen_random_uuid()::text; now_ms bigint := (extract(epoch from now())*1000)::bigint;
  t text := left(btrim(coalesce(p->>'t','')),80); co text := left(btrim(coalesce(p->>'co','')),60); cat text := left(btrim(coalesce(p->>'cat','')),30);
  g text := left(btrim(coalesce(p->>'g','')),30); ar text := left(btrim(coalesce(p->>'ar','')),40); ty text := coalesce(nullif(p->>'ty',''),'f');
  sal text := left(btrim(coalesce(p->>'sal','')),40); d text := left(btrim(coalesce(p->>'d','')),2000); cp text := btrim(coalesce(p->>'cp',''));
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err','auth'); end if;
  if length(t) < 3 or length(d) < 10 then return jsonb_build_object('err','title'); end if;
  if ty not in ('f','p','c') then return jsonb_build_object('err','bad'); end if;
  if cp <> '' and cp !~ '^07[0-9]{9}$' then return jsonb_build_object('err','phone'); end if;
  if not public.is_staff() and (select count(*) from public.jobs where data->>'u' = me and data->>'st' = 'a' and (data->>'ex')::bigint > now_ms) >= 5 then return jsonb_build_object('err','limit'); end if;
  insert into public.jobs(id, data) values (id, jsonb_build_object('id',id,'u',me,'t',t,'co',co,'cat',cat,'g',g,'ar',ar,'ty',ty,'sal',sal,'d',d,'cp',cp,'ts',now_ms,'ex',now_ms + 30*86400000,'st','a'));
  return jsonb_build_object('ok',1,'id',id);
end $f$;
grant execute on function public.jobs_add(jsonb) to authenticated;

create or replace function public.jobs_list(p_q text default null, p_g text default null, p_ty text default null, p_off int default 0) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare now_ms bigint := (extract(epoch from now())*1000)::bigint; q text := nullif(left(btrim(coalesce(p_q,'')),60),'');
begin
  return coalesce((select jsonb_agg(m.data order by (m.data->>'ts')::bigint desc) from (
    select data from public.jobs
    where (data->>'ex')::bigint > now_ms and data->>'st' = 'a' and coalesce(data->>'hid','0') <> '1' and not public.is_banned_phone(data->>'u')
      and (nullif(p_g,'') is null or data->>'g' = p_g) and (nullif(p_ty,'') is null or data->>'ty' = p_ty)
      and (q is null or (data->>'t') || ' ' || coalesce(data->>'co','') || ' ' || coalesce(data->>'cat','') || ' ' || coalesce(data->>'d','') ilike '%' || q || '%')
    order by (data->>'ts')::bigint desc offset greatest(coalesce(p_off,0),0) limit 60) m), '[]'::jsonb);
end $f$;
grant execute on function public.jobs_list(text,text,text,int) to anon, authenticated;

-- my jobs (any status) with applicant counts
create or replace function public.jobs_my() returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null then return jsonb_build_object('err','auth'); end if;
  return jsonb_build_object('ok',1,'rows',coalesce((select jsonb_agg(j.data || jsonb_build_object('n',(select count(*) from public.job_apps a where a.jid = j.id)) order by (j.data->>'ts')::bigint desc)
    from public.jobs j where j.data->>'u' = me),'[]'::jsonb));
end $f$;
grant execute on function public.jobs_my() to authenticated;

-- close / open / del (owner or staff), hide / unhide (staff only)
create or replace function public.jobs_set(p_id text, p_act text) returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); now_ms bigint := (extract(epoch from now())*1000)::bigint; r record;
begin
  if me is null then return jsonb_build_object('err','auth'); end if;
  select * into r from public.jobs where id = p_id and (data->>'u' = me or public.is_staff());
  if not found then return jsonb_build_object('err','gone'); end if;
  if p_act = 'close' then update public.jobs set data = data || '{"st":"c"}'::jsonb where id = p_id;
  elsif p_act = 'open' then update public.jobs set data = data || jsonb_build_object('st','a','ex',now_ms + 30*86400000) where id = p_id;
  elsif p_act = 'del' then delete from public.job_apps where jid = p_id; delete from public.jobs where id = p_id;
  elsif p_act in ('hide','unhide') and public.is_staff() then update public.jobs set data = data || jsonb_build_object('hid', case when p_act = 'hide' then 1 else 0 end) where id = p_id;
  else return jsonb_build_object('err','bad'); end if;
  return jsonb_build_object('ok',1);
end $f$;
grant execute on function public.jobs_set(text,text) to authenticated;

-- ---------- applications ----------
create or replace function public.job_apply(p_jid text, p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); j public.jobs; now_ms bigint := (extract(epoch from now())*1000)::bigint; id text := gen_random_uuid()::text;
  n text := left(btrim(coalesce(p->>'n','')),60); ph text := btrim(coalesce(p->>'ph','')); edu text := left(btrim(coalesce(p->>'edu','')),40);
  xp text := left(btrim(coalesce(p->>'xp','')),500); note text := left(btrim(coalesce(p->>'note','')),500); cv text := btrim(coalesce(p->>'cv','')); age int;
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err','auth'); end if;
  select * into j from public.jobs where jobs.id = p_jid;
  if not found or j.data->>'st' <> 'a' or (j.data->>'ex')::bigint < now_ms or coalesce(j.data->>'hid','0') = '1' then return jsonb_build_object('err','gone'); end if;
  if j.data->>'u' = me then return jsonb_build_object('err','own'); end if;
  if length(n) < 2 or ph !~ '^07[0-9]{9}$' then return jsonb_build_object('err','bad'); end if;
  begin age := nullif(p->>'age','')::int; exception when others then return jsonb_build_object('err','bad'); end;
  if age is not null and (age < 15 or age > 80) then return jsonb_build_object('err','bad'); end if;
  if cv <> '' and cv !~ ('^' || auth.uid()::text || '/[A-Za-z0-9._-]{3,120}$') then return jsonb_build_object('err','bad'); end if;
  if (select count(*) from public.job_apps where phone = me and (data->>'ts')::bigint > now_ms - 86400000) >= 15 then return jsonb_build_object('err','rate'); end if;
  insert into public.job_apps(id, jid, phone, data) values (id, p_jid, me, jsonb_build_object('n',n,'ph',ph,'age',age,'edu',edu,'xp',xp,'note',note,'cv',cv,'ts',now_ms))
    on conflict (jid, phone) do nothing;
  if not found then return jsonb_build_object('err','dup'); end if;
  insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k','ja','to',j.data->>'u','from',me,'pid',p_jid,'t',left(j.data->>'t',60),'ts',now_ms));
  return jsonb_build_object('ok',1);
end $f$;
grant execute on function public.job_apply(text,jsonb) to authenticated;

-- employer (or staff): applicants of one job
create or replace function public.job_apps_list(p_jid text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
begin
  if public.my_phone() is null then return jsonb_build_object('err','auth'); end if;
  if not exists (select 1 from public.jobs where id = p_jid and (data->>'u' = public.my_phone() or public.is_staff())) then return jsonb_build_object('err','gone'); end if;
  return jsonb_build_object('ok',1,'rows',coalesce((select jsonb_agg(a.data || jsonb_build_object('id',a.id) order by (a.data->>'ts')::bigint desc) from public.job_apps a where a.jid = p_jid),'[]'::jsonb));
end $f$;
grant execute on function public.job_apps_list(text) to authenticated;

-- applicant: my applications (+ job title/status)
create or replace function public.job_my_apps() returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null then return jsonb_build_object('err','auth'); end if;
  return jsonb_build_object('ok',1,'rows',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'jid',a.jid,'ts',a.data->>'ts','cv',a.data->>'cv','t',j.data->>'t','co',j.data->>'co','st',j.data->>'st') order by (a.data->>'ts')::bigint desc)
    from public.job_apps a left join public.jobs j on j.id = a.jid where a.phone = me),'[]'::jsonb));
end $f$;
grant execute on function public.job_my_apps() to authenticated;

create or replace function public.job_app_del(p_id text) returns jsonb language plpgsql security definer set search_path to 'public' as $f$
begin
  if public.my_phone() is null then return jsonb_build_object('err','auth'); end if;
  delete from public.job_apps where id = p_id and phone = public.my_phone();
  return jsonb_build_object('ok',1);
end $f$;
grant execute on function public.job_app_del(text) to authenticated;

-- expired jobs (+ their applications) are removed 7 days after expiry; CV files are removed by the client when the employer/applicant deletes
-- (storage rows can't be deleted from SQL). Daily at 03:17 UTC.
create or replace function public.jobs_sweep() returns void language plpgsql security definer set search_path to 'public' as $f$
declare now_ms bigint := (extract(epoch from now())*1000)::bigint;
begin
  delete from public.job_apps where jid in (select id from public.jobs where (data->>'ex')::bigint < now_ms - 7*86400000);
  delete from public.jobs where (data->>'ex')::bigint < now_ms - 7*86400000;
end $f$;
revoke all on function public.jobs_sweep() from public, anon, authenticated;
select cron.schedule('jobs_sweep', '17 3 * * *', 'select public.jobs_sweep()');

-- Rollback: select cron.unschedule('jobs_sweep'); drop the job_* / jobs_* / cv_ok functions; drop policies cvs_* on storage.objects; drop tables job_apps, jobs; (bucket 'cvs' must be emptied through the Storage API first).
-- Client (separate step, after this applies): "وظّفني" page (list + search + filters), publish form, apply sheet with CV upload, my jobs with applicants, CSV (Excel) + CV zip download, 'ja' notification row.
