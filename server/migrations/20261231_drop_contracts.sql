-- 2026-12-31 APPLIED (migration drop_contracts): remove the dead "عقودي" (contracts) backend.
-- The client no longer calls any of these (removed in v1.0.163). Checked on the live DB: no other function, trigger or policy references them;
-- the only dependency is the daily cron job 'purge-contracts' (calls purge_contracts()). public.contracts has 0 rows.
-- NOT touched on purpose (still used by other functions/policies): free_renew, want_near, wants_clean, visible_phones, data_rn.
select cron.unschedule('purge-contracts');
-- storage policies on the (empty) private bucket 'contracts' depended on the table; the bucket itself is kept
drop policy if exists ct_obj_sel on storage.objects;
drop policy if exists ct_obj_ins on storage.objects;
drop policy if exists ct_obj_del on storage.objects;
drop function if exists public.create_contract(text, text, text, text, text, text, text);
drop function if exists public.sign_contract(uuid, text, text);
drop function if exists public.purge_contracts();
drop table if exists public.contracts;
-- The contract files bucket (storage) is left as is; remove it separately only after confirming it holds no files you want to keep.
-- Rollback: recreate from the earlier contracts migration in this folder.
