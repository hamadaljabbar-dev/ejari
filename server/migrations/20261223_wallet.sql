-- 2026-12-23 APPLIED (migration wallet): in-app credit tables + service-only wallet_move; no client or edge-function use yet.
-- "رصيد إيجاري": prepaid in-app credit. Non-withdrawable, non-transferable. Money in = SwiftPay top-up (edge fn kind 'topup'),
-- money out = spending on the existing paid kinds (pub, pin, want, promo, renew) instead of the gateway.
-- Security model (same as the rest of the project): RLS on, NO policies; clients only call wallet_get(); every balance change
-- goes through service-only functions (edge function with the service role) or staff-only grant. Every change is one ledger row.

create table if not exists public.wallets (
  phone      text primary key,
  bal        bigint not null default 0 check (bal >= 0),      -- IQD, whole dinars
  tin        bigint not null default 0,                        -- lifetime top-ups + grants
  tout       bigint not null default 0,                        -- lifetime spend
  ts         bigint not null default (extract(epoch from now())*1000)::bigint
);
alter table public.wallets enable row level security;

create table if not exists public.wallet_tx (
  id         uuid primary key default gen_random_uuid(),
  phone      text not null,
  delta      bigint not null check (delta <> 0),               -- + credit / - debit
  bal_after  bigint not null check (bal_after >= 0),
  kind       text not null check (kind in ('topup','spend','refund','grant','adjust')),
  ref        text not null,                                    -- pays.id for topup/spend, 'adm:<uuid>' for grants
  note       text not null default '',
  ts         bigint not null default (extract(epoch from now())*1000)::bigint
);
alter table public.wallet_tx enable row level security;
-- idempotency: the same payment can never credit/debit twice (webhook + status poll race)
create unique index if not exists wallet_tx_kind_ref on public.wallet_tx(kind, ref);
create index if not exists wallet_tx_phone_ts on public.wallet_tx(phone, ts desc);

-- ---- internal mover. service role / staff only. Returns {ok,bal} | {err}
create or replace function public.wallet_move(p_phone text, p_delta bigint, p_kind text, p_ref text, p_note text default '')
returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare w public.wallets; nb bigint; cfg jsonb; cap bigint; mx bigint; dayin bigint;
begin
  if not (public.is_service() or public.is_staff()) then return jsonb_build_object('err','auth'); end if;
  if p_delta = 0 or p_phone is null or p_phone !~ '^0[0-9]{10}$' then return jsonb_build_object('err','bad'); end if;
  if public.is_banned_phone(p_phone) and p_delta < 0 then return jsonb_build_object('err','auth'); end if;
  -- already applied? return the same result (idempotent)
  if exists (select 1 from public.wallet_tx where kind = p_kind and ref = p_ref) then
    return jsonb_build_object('ok',1,'dup',1,'bal',(select bal from public.wallets where phone = p_phone));
  end if;
  insert into public.wallets(phone) values (p_phone) on conflict do nothing;
  select * into w from public.wallets where phone = p_phone for update;   -- row lock: serialises concurrent spends
  nb := w.bal + p_delta;
  if nb < 0 then return jsonb_build_object('err','funds','bal',w.bal); end if;
  if p_delta > 0 and p_kind = 'topup' then                                  -- abuse limits (settings.cfg, with safe defaults)
    select coalesce(data->'cfg','{}'::jsonb) into cfg from public.settings where id = 'main';
    mx := coalesce(nullif(cfg->>'walletMax','')::bigint, 500000);
    cap := coalesce(nullif(cfg->>'walletDayCap','')::bigint, 200000);
    select coalesce(sum(delta),0) into dayin from public.wallet_tx where phone = p_phone and kind = 'topup' and ts > (extract(epoch from now())*1000)::bigint - 86400000;
    if nb > mx then return jsonb_build_object('err','max','bal',w.bal); end if;
    if dayin + p_delta > cap then return jsonb_build_object('err','daycap','bal',w.bal); end if;
  end if;
  update public.wallets set bal = nb, tin = tin + greatest(p_delta,0), tout = tout + greatest(-p_delta,0),
    ts = (extract(epoch from now())*1000)::bigint where phone = p_phone;
  insert into public.wallet_tx(phone, delta, bal_after, kind, ref, note) values (p_phone, p_delta, nb, p_kind, p_ref, left(coalesce(p_note,''),120));
  return jsonb_build_object('ok',1,'bal',nb);
end $f$;
revoke all on function public.wallet_move(text,bigint,text,text,text) from public, anon, authenticated;
grant execute on function public.wallet_move(text,bigint,text,text,text) to service_role;

-- ---- client read: my balance + last 30 movements
create or replace function public.wallet_get() returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null then return jsonb_build_object('err','auth'); end if;
  return jsonb_build_object('ok',1,
    'bal', coalesce((select bal from public.wallets where phone = me), 0),
    'tx', coalesce((select jsonb_agg(jsonb_build_object('d',delta,'b',bal_after,'k',kind,'n',note,'ts',ts) order by ts desc)
            from (select * from public.wallet_tx where phone = me order by ts desc limit 30) t), '[]'::jsonb));
end $f$;
grant execute on function public.wallet_get() to authenticated;

-- ---- staff: grant / adjust (welcome credit, goodwill refund). Never negative below zero (wallet_move enforces).
create or replace function public.wallet_grant(p_phone text, p_amount bigint, p_note text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
begin
  if not public.is_staff() then return jsonb_build_object('err','auth'); end if;
  if abs(p_amount) > 1000000 then return jsonb_build_object('err','bad'); end if;
  return public.wallet_move(p_phone, p_amount, case when p_amount > 0 then 'grant' else 'adjust' end, 'adm:' || gen_random_uuid()::text, p_note);
end $f$;
grant execute on function public.wallet_grant(text,bigint,text) to authenticated;

-- ---- staff: liability overview (what we owe users in credit) + 30-day flow
create or replace function public.wallet_stats() returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare s bigint := (extract(epoch from now())*1000)::bigint - 30*86400000;
begin
  if not public.is_staff() then return jsonb_build_object('err','auth'); end if;
  return jsonb_build_object('ok',1,
    'holders', (select count(*) from public.wallets where bal > 0),
    'liability', coalesce((select sum(bal) from public.wallets), 0),
    'topup30', coalesce((select sum(delta) from public.wallet_tx where kind='topup' and ts > s), 0),
    'spend30', coalesce((select -sum(delta) from public.wallet_tx where kind='spend' and ts > s), 0),
    'top', coalesce((select jsonb_agg(x) from (select phone, bal from public.wallets order by bal desc limit 10) x), '[]'::jsonb));
end $f$;
grant execute on function public.wallet_stats() to authenticated;

-- Edge function changes (server/swiftpay/index.ts, separate approval):
--  * kind 'topup': body.pack in cfg.walletPacks (default [10000,25000,50000]); price from settings, never the client. markPaid -> fulfil 'topup'
--    -> wallet_move(user, +amt, 'topup', pays.id). Package tops obey walletMax / walletDayCap.
--  * init for pub/pin/want/promo/renew accepts body.wallet=1: after all existing validation, compute price, call wallet_move(user, -price, 'spend', ref),
--    on ok create a pays row (gateway 'wallet', st 'مدفوع') and run fulfil() immediately; if fulfil throws, wallet_move(+price,'refund', ref||'r').
--    Not enough balance -> {err:'funds', bal} and the client falls back to the gateway.
--  * freeRenew / free paths unchanged.
