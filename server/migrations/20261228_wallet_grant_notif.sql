-- 2026-12-28 APPLIED (migration wallet_grant_notif): notify the user when staff grants wallet balance.
-- Cause: wallet_grant -> wallet_move only changes the balance; only the gateway top-up (swiftpay) inserted the 'wt' notification.
-- Fix: after a successful positive grant (not a duplicate), insert the same 'wt' notif (t = amount) the gateway path uses.
-- The existing push_notifs trigger sends the push ("💰 تم شحن رصيدك" + amount), and the client already renders kind 'wt'.
create or replace function public.wallet_grant(p_phone text, p_amount bigint, p_note text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare r jsonb;
begin
  if not public.is_staff() then return jsonb_build_object('err','auth'); end if;
  if abs(p_amount) > 1000000 then return jsonb_build_object('err','bad'); end if;
  r := public.wallet_move(p_phone, p_amount, case when p_amount > 0 then 'grant' else 'adjust' end, 'adm:' || gen_random_uuid()::text, p_note);
  if p_amount > 0 and (r->>'ok') = '1' and r->>'dup' is null then
    insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k','wt','to',p_phone,'from','support','pid','','t',p_amount::text,'ts',(extract(epoch from now())*1000)::bigint));
  end if;
  return r;
end $f$;
