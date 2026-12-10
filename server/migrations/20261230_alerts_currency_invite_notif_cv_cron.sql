-- 2026-12-30 APPLIED (migration alerts_currency_invite_notif_cv_cron). Three small follow-ups:
-- (1) car alerts understand currency (IQD vs USD), (2) notify both sides on the invite reward, (3) daily CV cleanup schedule.
-- Needs the edge function server/cv-sweep deployed first (verify_jwt false, called by cron like story_gc).

-- ---------- (1) car alert currency ----------
-- "أعلى سعر" was compared as a raw number, so a 14,000,000 IQD alert could match a 14,000,000 USD car (or an alert of 14,000 USD match a 13,000 IQD car).
-- Now an alert has a currency ('i' IQD default, 'u' USD) and the price filter only applies to cars in the same currency.
alter table public.car_alerts add column if not exists cu text not null default 'i' check (cu in ('i','u'));

create or replace function public._car_match(a public.car_alerts, d jsonb) returns boolean language sql immutable as $f$
  select (a.mk is null or a.mk = d->>'mk') and (a.md is null or (d->>'md') ilike '%' || a.md || '%')
     and (a.y1 is null or (d->>'yr')::int >= a.y1) and (a.y2 is null or (d->>'yr')::int <= a.y2)
     and (a.p2 is null or (coalesce(d->>'cu','i') = a.cu and (d->>'p')::numeric <= a.p2))
     and (a.fu is null or a.fu = d->>'fu') and (a.g is null or a.g = d->>'g')
$f$;
revoke all on function public._car_match(public.car_alerts, jsonb) from public, anon, authenticated;

-- car_alert_add: same as before + reads p->>'cu'
create or replace function public.car_alert_add(p jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); a public.car_alerts; yr_max int := extract(year from now())::int + 1;
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err','auth'); end if;
  a.id := gen_random_uuid(); a.phone := me;
  a.mk := nullif(left(btrim(coalesce(p->>'mk','')),30),'');
  a.md := nullif(left(regexp_replace(btrim(coalesce(p->>'md','')),'[%_\\]','','g'),40),'');
  a.g  := nullif(left(btrim(coalesce(p->>'g','')),30),'');
  a.fu := nullif(p->>'fu','');
  a.cu := case when p->>'cu' = 'u' then 'u' else 'i' end;
  begin a.y1 := nullif(p->>'y1','')::int; a.y2 := nullif(p->>'y2','')::int; a.p2 := nullif(p->>'p2','')::numeric;
  exception when others then return jsonb_build_object('err','bad'); end;
  if a.fu is not null and a.fu not in ('b','d','h','e') then return jsonb_build_object('err','bad'); end if;
  if (a.y1 is not null and (a.y1 < 1980 or a.y1 > yr_max)) or (a.y2 is not null and (a.y2 < 1980 or a.y2 > yr_max)) then return jsonb_build_object('err','year'); end if;
  if a.p2 is not null and (a.p2 <= 0 or a.p2 > 100000000000) then return jsonb_build_object('err','price'); end if;
  if a.mk is null and a.md is null and a.p2 is null and a.y1 is null and a.y2 is null then return jsonb_build_object('err','empty'); end if;
  delete from public.car_alerts where phone = me and ex < (extract(epoch from now())*1000)::bigint;
  if (select count(*) from public.car_alerts where phone = me) >= 5 then return jsonb_build_object('err','limit'); end if;
  a.ts := (extract(epoch from now())*1000)::bigint; a.ex := a.ts + 60*86400000;
  insert into public.car_alerts values (a.*);
  return jsonb_build_object('ok',1,'id',a.id,'hits',public._car_alert_hits(a));
end $f$;
grant execute on function public.car_alert_add(jsonb) to authenticated;

-- car_alerts_my: same as before + cu
create or replace function public.car_alerts_my() returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null then return jsonb_build_object('err','auth'); end if;
  return jsonb_build_object('ok',1,'rows',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'mk',a.mk,'md',a.md,'y1',a.y1,'y2',a.y2,'p2',a.p2,'cu',a.cu,'fu',a.fu,'g',a.g,'ts',a.ts,'ex',a.ex,'hits',public._car_alert_hits(a)) order by a.ts desc)
    from public.car_alerts a where a.phone = me and a.ex > (extract(epoch from now())*1000)::bigint),'[]'::jsonb));
end $f$;
grant execute on function public.car_alerts_my() to authenticated;

-- ---------- (2) invite reward notification ----------
-- Same logic as invite_reward in 20261225 + a 'wt' notification (💰 تم شحن رصيدك + amount) for each side that was actually credited (not a duplicate).
create or replace function public.invite_reward(p_inviter text, p_invitee text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare cfg jsonb; amt bigint; cap int; n int; r jsonb; now_ms bigint := (extract(epoch from now())*1000)::bigint;
begin
  if not public.is_service() then return jsonb_build_object('err','auth'); end if;
  if p_inviter is null or p_invitee is null or p_inviter = p_invitee then return jsonb_build_object('err','bad'); end if;
  select coalesce(data->'cfg','{}'::jsonb) into cfg from public.settings where id = 'main';
  amt := coalesce(nullif(cfg->>'invReward','')::bigint, 1000);
  cap := coalesce(nullif(cfg->>'invDayCap','')::int, 10);
  if amt <= 0 then return jsonb_build_object('ok',1,'off',1); end if;
  select count(*) into n from public.wallet_tx where kind = 'grant' and ref like 'invr:%' and phone = p_inviter and ts > now_ms - 86400000;
  r := public._wallet_credit(p_invitee, amt, 'invj:' || p_invitee, 'مكافأة الانضمام بدعوة');
  if (r->>'ok') = '1' and r->>'dup' is null then
    insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k','wt','to',p_invitee,'from','support','pid','','t',amt::text,'ts',now_ms));
  end if;
  if n < cap then
    r := public._wallet_credit(p_inviter, amt, 'invr:' || p_invitee, 'مكافأة دعوة صديق');
    if (r->>'ok') = '1' and r->>'dup' is null then
      insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k','wt','to',p_inviter,'from','support','pid','','t',amt::text,'ts',now_ms));
    end if;
  end if;
  return jsonb_build_object('ok',1,'amt',amt,'capped', n >= cap);
end $f$;
revoke all on function public.invite_reward(text,text) from public, anon, authenticated;
grant execute on function public.invite_reward(text,text) to service_role;

-- ---------- (3) daily CV cleanup (03:10 UTC; jobs_sweep keeps running at 03:17 UTC) ----------
select cron.schedule('cv_sweep', '10 3 * * *', $c$select net.http_post(url := 'https://ekwbasxspwqynfelyhkr.supabase.co/functions/v1/cv-sweep', body := '{}'::jsonb);$c$);

-- Rollback: select cron.unschedule('cv_sweep'); alter table public.car_alerts drop column cu; restore _car_match/car_alert_add/car_alerts_my/invite_reward from 20261226 / 20261225.
