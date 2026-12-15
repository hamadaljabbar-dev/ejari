-- Independent staging change. Apply only to a sanitized jobs schema.
begin;
create table public.cv_cleanup_queue (
  path text primary key,
  queued_at timestamptz not null default now(),
  retry_after timestamptz not null default now()
);
alter table public.cv_cleanup_queue enable row level security;
revoke all on public.cv_cleanup_queue from public, anon, authenticated;
grant select, update, delete on public.cv_cleanup_queue to service_role;
create index cv_cleanup_due on public.cv_cleanup_queue(retry_after);
create index job_apps_cv_lookup on public.job_apps ((data->>'cv'));

create function public.queue_removed_cv() returns trigger
language plpgsql security definer set search_path = '' as $$
declare p text := old.data->>'cv';
begin
  if p ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[A-Za-z0-9._-]{3,120}$' then
    insert into public.cv_cleanup_queue(path) values (p)
      on conflict(path) do update set queued_at=clock_timestamp(), retry_after=now();
  end if;
  return old;
end $$;
revoke all on function public.queue_removed_cv() from public, anon, authenticated;
create trigger queue_cv_after_delete after delete on public.job_apps
for each row execute function public.queue_removed_cv();
commit;
