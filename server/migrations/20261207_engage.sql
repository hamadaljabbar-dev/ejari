-- APPLIED to production (engage_price_drop_weekly_digest). Two re-engagement notifications.
-- 1) 'dr' (price drop): when an approved ad's price falls by 3% or more, everybody who has it in favorites (profiles.data.fv) is notified.
--    The owner never gets it; at most one per (ad, user) per 6 hours so flapping prices don't spam.
-- 2) 'wk' (weekly digest): every Thursday 12:00 UTC (15:00 Baghdad) users with a saved search or a favorite get
--    "N new ads in your area this week" (area = governorate of their newest saved search, default Kirkuk), only if N > 0 and
--    only once per 5 days. In-app notification + the existing push trigger.
create or replace function public.price_drop_tg() returns trigger
language plpgsql security definer set search_path to 'public' as $f$
declare o numeric; n numeric; pid text := coalesce(new.data->>'id', new.id); r record; ts bigint := (extract(epoch from now())*1000)::bigint;
begin
  if public.ji(new.data->'ok') <> 1 or public.ji(new.data->'pd') = 1 then return null; end if;
  o := case when coalesce(old.data->>'price','') ~ '^[0-9]+(\.[0-9]+)?$' then (old.data->>'price')::numeric end;
  n := case when coalesce(new.data->>'price','') ~ '^[0-9]+(\.[0-9]+)?$' then (new.data->>'price')::numeric end;
  if o is null or n is null or o <= 0 or n <= 0 or n > o * 0.97 or pid !~ '^[0-9]{1,16}$' then return null; end if;
  perform set_config('ejari.rpc', '1', true);
  for r in
    select pf.phone from public.profiles pf
    where public.ji(pf.data->'ban') = 0 and pf.phone <> coalesce(new.data->>'owner', '')
      and jsonb_typeof(pf.data->'fv') = 'array' and (pf.data->'fv') @> to_jsonb(pid::numeric)
      and not exists (select 1 from public.notifs x where x.data->>'k' = 'dr' and x.data->>'to' = pf.phone and x.data->>'pid' = pid
                      and (x.data->>'ts')::numeric > ts - 6*3600*1000)
  loop
    insert into public.notifs(id, data) values (gen_random_uuid()::text,
      jsonb_build_object('k', 'dr', 'to', r.phone, 'from', 'support', 'pid', pid, 't', to_char(n, 'FM999G999G999G999'), 'ts', ts));
  end loop;
  perform set_config('ejari.rpc', '', true);
  return null;
end $f$;
drop trigger if exists price_drop_tg on public.props;
create trigger price_drop_tg after update on public.props for each row when (old.data->>'price' is distinct from new.data->>'price') execute function public.price_drop_tg();
revoke execute on function public.price_drop_tg() from public, anon, authenticated;

create or replace function public.weekly_digest() returns int
language plpgsql security definer set search_path to 'public' as $f$
declare ts bigint := (extract(epoch from now())*1000)::bigint; r record; c int; sent int := 0;
begin
  perform set_config('ejari.rpc', '1', true);
  for r in
    select pf.phone,
           coalesce((select nullif(s.data->>'g','') from public.searches s where s.data->>'u' = pf.phone and nullif(s.data->>'g','*') is not null order by (s.data->>'ts')::numeric desc nulls last limit 1), 'كركوك') as gov
    from public.profiles pf
    where public.ji(pf.data->'ban') = 0
      and (exists (select 1 from public.searches s where s.data->>'u' = pf.phone and public.ji(s.data->'off') = 0)
           or (jsonb_typeof(pf.data->'fv') = 'array' and jsonb_array_length(pf.data->'fv') > 0))
      and not exists (select 1 from public.notifs x where x.data->>'k' = 'wk' and x.data->>'to' = pf.phone and (x.data->>'ts')::numeric > ts - 5*86400*1000)
  loop
    select count(*) into c from public.props p
    where public.ji(p.data->'ok') = 1 and public.ji(p.data->'pd') <> 1 and p.data->>'owner' is distinct from r.phone
      and coalesce(nullif(p.data->>'gov',''), 'كركوك') = r.gov
      and coalesce(p.data->>'id', p.id) ~ '^[0-9]{13}$' and coalesce(p.data->>'id', p.id)::bigint > ts - 7*86400*1000;
    if c > 0 then
      insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k', 'wk', 'to', r.phone, 'from', 'support', 't', c::text, 'ts', ts));
      sent := sent + 1;
    end if;
  end loop;
  perform set_config('ejari.rpc', '', true);
  return sent;
end $f$;
revoke execute on function public.weekly_digest() from public, anon, authenticated;
select cron.schedule('weekly-digest', '0 12 * * 4', $c$select public.weekly_digest()$c$);
