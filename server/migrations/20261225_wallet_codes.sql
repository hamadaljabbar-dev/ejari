-- 2026-12-25 APPLIED (migration wallet_codes_invite_video_discount): wallet voucher codes, server-side invite reward, video discount codes.
-- Replaces the client-side forgeable "free publish code" (S.me.codes) and invite credit (u.credit).
-- Security model is the same as the wallet: RLS on, NO policies. Clients only call the RPCs below; every balance change is one
-- ledger row in wallet_tx (kind 'grant', unique(kind,ref) makes each code / each invited friend pay exactly once).
-- settings.cfg keys (all optional, with defaults): invReward (1000), invDayCap (10 friends/day per inviter), vidPct (10), vidMin (8 seconds), vidHours (24).

-- ---------- internal credit helper (no auth check; NOT callable by clients) ----------
create or replace function public._wallet_credit(p_phone text, p_amt bigint, p_ref text, p_note text)
returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare w public.wallets; nb bigint;
begin
  if p_amt <= 0 or p_phone is null or p_phone !~ '^0[0-9]{10}$' then return jsonb_build_object('err','bad'); end if;
  if exists (select 1 from public.wallet_tx where kind = 'grant' and ref = p_ref) then
    return jsonb_build_object('ok',1,'dup',1,'bal',(select bal from public.wallets where phone = p_phone));
  end if;
  insert into public.wallets(phone) values (p_phone) on conflict do nothing;
  select * into w from public.wallets where phone = p_phone for update;
  nb := w.bal + p_amt;
  update public.wallets set bal = nb, tin = tin + p_amt, ts = (extract(epoch from now())*1000)::bigint where phone = p_phone;
  insert into public.wallet_tx(phone, delta, bal_after, kind, ref, note) values (p_phone, p_amt, nb, 'grant', p_ref, left(coalesce(p_note,''),120));
  return jsonb_build_object('ok',1,'bal',nb);
end $f$;
revoke all on function public._wallet_credit(text,bigint,text,text) from public, anon, authenticated;

-- ---------- 1) voucher codes: admin mints, user redeems ----------
create table if not exists public.wallet_codes (
  code     text primary key,                       -- EJ-XXXX-XXXX
  amt      bigint not null check (amt between 1000 and 1000000),
  note     text not null default '',               -- e.g. office name / "cash payment"
  st       text not null default 'new' check (st in ('new','used','void')),
  by_phone text not null default '',
  ts       bigint not null default (extract(epoch from now())*1000)::bigint,
  exp      bigint not null default ((extract(epoch from now())*1000)::bigint + 90::bigint*86400000),
  used_by  text,
  used_ts  bigint
);
alter table public.wallet_codes enable row level security;

create table if not exists public.wallet_redeem_fail (phone text not null, ts bigint not null default (extract(epoch from now())*1000)::bigint);
alter table public.wallet_redeem_fail enable row level security;
create index if not exists wallet_redeem_fail_p on public.wallet_redeem_fail(phone, ts desc);

-- staff: mint 1..50 codes of one amount. Returns {ok, codes:[{code,amt}]}
create or replace function public.wallet_code_mint(p_amt bigint, p_note text default '', p_n int default 1)
returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare alpha text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; c text; rc jsonb := '[]'::jsonb; i int := 0; k int; tries int := 0;
begin
  if not public.is_staff() then return jsonb_build_object('err','auth'); end if;
  if p_amt is null or p_amt < 1000 or p_amt > 1000000 or p_n < 1 or p_n > 50 then return jsonb_build_object('err','bad'); end if;
  while i < p_n and tries < 500 loop
    tries := tries + 1; c := 'EJ-';
    for k in 1..8 loop
      c := c || substr(alpha, 1 + floor(random()*length(alpha))::int, 1);
      if k = 4 then c := c || '-'; end if;
    end loop;
    begin
      insert into public.wallet_codes(code, amt, note, by_phone) values (c, p_amt, left(coalesce(p_note,''),60), coalesce(public.my_phone(),''));
      rc := rc || jsonb_build_object('code', c, 'amt', p_amt); i := i + 1;
    exception when unique_violation then null; end;
  end loop;
  return jsonb_build_object('ok',1,'codes',rc);
end $f$;
grant execute on function public.wallet_code_mint(bigint,text,int) to authenticated;

-- staff: last 100 codes (status) so the admin can see which were used and by whom
create or replace function public.wallet_codes_list() returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
begin
  if not public.is_staff() then return jsonb_build_object('err','auth'); end if;
  return jsonb_build_object('ok',1,'rows',coalesce((select jsonb_agg(to_jsonb(x)) from (
    select code, amt, note, st, ts, exp, used_by, used_ts from public.wallet_codes order by ts desc limit 100) x),'[]'::jsonb));
end $f$;
grant execute on function public.wallet_codes_list() to authenticated;

-- staff: cancel an unused code
create or replace function public.wallet_code_void(p_code text) returns jsonb language plpgsql security definer set search_path to 'public' as $f$
begin
  if not public.is_staff() then return jsonb_build_object('err','auth'); end if;
  update public.wallet_codes set st = 'void' where code = upper(btrim(p_code)) and st = 'new';
  return jsonb_build_object('ok', found);
end $f$;
grant execute on function public.wallet_code_void(text) to authenticated;

-- user: redeem. One shot, atomic (the UPDATE claims the code), max 8 wrong tries per hour per user.
create or replace function public.wallet_redeem(p_code text) returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); c text := upper(regexp_replace(coalesce(p_code,''),'[^A-Za-z0-9]','','g')); k text; r public.wallet_codes; res jsonb; now_ms bigint := (extract(epoch from now())*1000)::bigint;
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err','auth'); end if;
  if (select count(*) from public.wallet_redeem_fail where phone = me and ts > now_ms - 3600000) >= 8 then return jsonb_build_object('err','rate'); end if;
  if length(c) <> 10 or left(c,2) <> 'EJ' then
    insert into public.wallet_redeem_fail(phone) values (me); return jsonb_build_object('err','bad_code');
  end if;
  k := 'EJ-' || substr(c,3,4) || '-' || substr(c,7,4);
  update public.wallet_codes set st = 'used', used_by = me, used_ts = now_ms
    where code = k and st = 'new' and exp > now_ms returning * into r;
  if not found then
    insert into public.wallet_redeem_fail(phone) values (me); return jsonb_build_object('err','bad_code');
  end if;
  res := public._wallet_credit(me, r.amt, 'code:' || k, 'شحن بكود ' || k);
  return jsonb_build_object('ok',1,'amt',r.amt,'bal',res->'bal');
end $f$;
grant execute on function public.wallet_redeem(text) to authenticated;

-- ---------- 2) invite reward (called ONLY by the ejari-auth edge function after a verified signup) ----------
-- both sides get cfg.invReward (default 1000). Once per invited phone; inviter capped per day.
create or replace function public.invite_reward(p_inviter text, p_invitee text) returns jsonb
language plpgsql security definer set search_path to 'public' as $f$
declare cfg jsonb; amt bigint; cap int; n int; now_ms bigint := (extract(epoch from now())*1000)::bigint;
begin
  if not public.is_service() then return jsonb_build_object('err','auth'); end if;
  if p_inviter is null or p_invitee is null or p_inviter = p_invitee then return jsonb_build_object('err','bad'); end if;
  select coalesce(data->'cfg','{}'::jsonb) into cfg from public.settings where id = 'main';
  amt := coalesce(nullif(cfg->>'invReward','')::bigint, 1000);
  cap := coalesce(nullif(cfg->>'invDayCap','')::int, 10);
  if amt <= 0 then return jsonb_build_object('ok',1,'off',1); end if;
  select count(*) into n from public.wallet_tx where kind = 'grant' and ref like 'invr:%' and phone = p_inviter and ts > now_ms - 86400000;
  perform public._wallet_credit(p_invitee, amt, 'invj:' || p_invitee, 'مكافأة الانضمام بدعوة');
  if n < cap then perform public._wallet_credit(p_inviter, amt, 'invr:' || p_invitee, 'مكافأة دعوة صديق'); end if;
  return jsonb_build_object('ok',1,'amt',amt,'capped', n >= cap);
end $f$;
revoke all on function public.invite_reward(text,text) from public, anon, authenticated;
grant execute on function public.invite_reward(text,text) to service_role;

-- ---------- 3) video discount codes ----------
-- flow: vid_start() when the video begins -> vid_claim() after it ends (server checks min watch time, 1 code / 24h) -> code is typed in the
-- publish form; swiftpay reserves it (vid_reserve) at init and confirms it (vid_confirm) when the payment is fulfilled.
create table if not exists public.vid_state (phone text primary key, started bigint not null default 0, last_claim bigint not null default 0);
alter table public.vid_state enable row level security;
create table if not exists public.vid_codes (
  code text primary key, phone text not null, pct int not null check (pct between 1 and 90),
  ts bigint not null default (extract(epoch from now())*1000)::bigint, exp bigint not null,
  st text not null default 'new' check (st in ('new','used')), res_ref text, res_ts bigint
);
alter table public.vid_codes enable row level security;
create index if not exists vid_codes_phone on public.vid_codes(phone, ts desc);

create or replace function public.vid_start() returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null then return jsonb_build_object('err','auth'); end if;
  insert into public.vid_state(phone, started) values (me, (extract(epoch from now())*1000)::bigint)
    on conflict (phone) do update set started = excluded.started;
  return jsonb_build_object('ok',1);
end $f$;
grant execute on function public.vid_start() to authenticated;

create or replace function public.vid_claim() returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone(); s public.vid_state; cfg jsonb; v_pct int; mn int; hrs int; alpha text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; c text := 'EJV-'; k int; now_ms bigint := (extract(epoch from now())*1000)::bigint;
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err','auth'); end if;
  select coalesce(data->'cfg','{}'::jsonb) into cfg from public.settings where id = 'main';
  v_pct := least(90, greatest(0, coalesce(nullif(cfg->>'vidPct','')::int, 10)));
  mn  := coalesce(nullif(cfg->>'vidMin','')::int, 8);
  hrs := coalesce(nullif(cfg->>'vidHours','')::int, 24);
  if v_pct <= 0 then return jsonb_build_object('err','off'); end if;
  select * into s from public.vid_state where phone = me for update;
  if not found or s.started = 0 or now_ms - s.started < mn * 1000 then return jsonb_build_object('err','early'); end if;
  if s.last_claim > now_ms - hrs * 3600000 then
    return jsonb_build_object('err','wait','code',(select code from public.vid_codes where phone = me and st = 'new' and exp > now_ms order by ts desc limit 1),
      'pct',(select pct from public.vid_codes where phone = me and st = 'new' and exp > now_ms order by ts desc limit 1));
  end if;
  for k in 1..6 loop c := c || substr(alpha, 1 + floor(random()*length(alpha))::int, 1); end loop;
  insert into public.vid_codes(code, phone, pct, exp) values (c, me, v_pct, now_ms + hrs * 3600000);
  update public.vid_state set last_claim = now_ms, started = 0 where phone = me;
  return jsonb_build_object('ok',1,'code',c,'pct',v_pct,'exp',now_ms + hrs * 3600000);
end $f$;
grant execute on function public.vid_claim() to authenticated;

-- client preview (the real check happens again in swiftpay): {pct} for my own valid code
create or replace function public.vid_check(p_code text) returns jsonb language sql stable security definer set search_path to 'public' as $f$
  select coalesce((select jsonb_build_object('ok',1,'pct',pct,'exp',exp) from public.vid_codes
    where code = upper(btrim(p_code)) and phone = public.my_phone() and st = 'new' and exp > (extract(epoch from now())*1000)::bigint), jsonb_build_object('err','bad_code'))
$f$;
grant execute on function public.vid_check(text) to authenticated;

-- service-only: reserve at payment init (30 min), confirm at fulfil
create or replace function public.vid_reserve(p_code text, p_phone text, p_ref text) returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare r public.vid_codes; now_ms bigint := (extract(epoch from now())*1000)::bigint;
begin
  if not public.is_service() then return jsonb_build_object('err','auth'); end if;
  update public.vid_codes set res_ref = p_ref, res_ts = now_ms
    where code = upper(btrim(p_code)) and phone = p_phone and st = 'new' and exp > now_ms and (res_ts is null or res_ts < now_ms - 1800000 or res_ref = p_ref)
    returning * into r;
  if not found then return jsonb_build_object('err','bad_code'); end if;
  return jsonb_build_object('ok',1,'pct',r.pct);
end $f$;
revoke all on function public.vid_reserve(text,text,text) from public, anon, authenticated;
grant execute on function public.vid_reserve(text,text,text) to service_role;

create or replace function public.vid_confirm(p_ref text) returns jsonb language plpgsql security definer set search_path to 'public' as $f$
begin
  if not public.is_service() then return jsonb_build_object('err','auth'); end if;
  update public.vid_codes set st = 'used' where res_ref = p_ref and st = 'new';
  return jsonb_build_object('ok', found);
end $f$;
revoke all on function public.vid_confirm(text) from public, anon, authenticated;
grant execute on function public.vid_confirm(text) to service_role;

-- ---------- Edge function changes (separate approval, deployed AFTER this migration) ----------
--  ejari-auth (signup): replace the u.credit grant with db.rpc('invite_reward', {p_inviter: ip.phone, p_invitee: phone}) after createAccount (keeps prof.inv for stats).
--  swiftpay: priceFor(pub) also accepts a video code (EJV-...): vid_reserve(code,user,ref) -> price*(100-pct)/100; vid_confirm(ref) in fulfil; wallet path confirms at once.
--                           topup (gateway packs) stays as is. The admin promo code (check_promo) stays.
-- Rollback: drop the 3 new tables and the functions above; nothing else is touched.
