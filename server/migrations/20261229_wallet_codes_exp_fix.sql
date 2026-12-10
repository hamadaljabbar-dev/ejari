-- 2026-12-29 APPLIED (migration wallet_codes_exp_fix): fix "تعذر الإنشاء" when minting wallet codes.
-- Cause: wallet_codes.exp default was (now_ms)::bigint + 90*86400000; 90*86400000 = 7.776e9 is evaluated as int4 -> "integer out of range" on every insert.
-- Fix: make the constant bigint. No data change (the table is empty, nothing could be inserted).
alter table public.wallet_codes alter column exp set default ((extract(epoch from now())*1000)::bigint + 90::bigint*86400000);
