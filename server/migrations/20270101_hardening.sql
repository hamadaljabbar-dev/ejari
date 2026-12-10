-- DRAFT (not applied): low-risk hardening before launch.
-- 1) Pin search_path on two functions flagged by the advisor.
alter function public._car_match(car_alerts, jsonb) set search_path = public;
alter function public.data_rn(jsonb) set search_path = public;

-- 2) Primary key for wallet_redeem_fail (phone, ts) so the table is not heap-only.
--    Remove any exact duplicates first so the PK can be created.
delete from public.wallet_redeem_fail a
 using public.wallet_redeem_fail b
 where a.ctid < b.ctid and a.phone = b.phone and a.ts = b.ts;
alter table public.wallet_redeem_fail add primary key (phone, ts);
