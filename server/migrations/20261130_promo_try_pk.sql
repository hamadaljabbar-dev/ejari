-- promo_try had no primary key (Supabase performance advisor 0004). Surrogate key added; inserts keep using (phone) only.
alter table public.promo_try add column if not exists id bigint generated always as identity;
do $$ begin
  if not exists (select 1 from pg_constraint where conrelid='public.promo_try'::regclass and contype='p') then
    alter table public.promo_try add primary key (id);
  end if;
end $$;
