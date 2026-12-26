-- Daily lucky wheel: one free spin per phone per Baghdad day. The server picks the prize.
-- Prizes: discount code (vid_codes, same as the video discount, 3 days) or 250 IQD wallet credit (daily cap for everyone).
-- Settings (settings main cfg): spinOff='1' turns it off, spinCap = max wallet credit given per day in total (default 5000).
create table if not exists public.spins (
  id uuid primary key default gen_random_uuid(),
  phone text not null,
  day text not null,
  prize text not null,            -- 'pct' | 'wallet' | 'none'
  val int not null default 0,     -- percent or IQD
  code text,
  ts bigint not null default ((extract(epoch from now())*1000)::bigint),
  unique (phone, day)
);
alter table public.spins enable row level security;
revoke all on public.spins from anon, authenticated;

create or replace function public.spin_play() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me text := public.my_phone(); cfg jsonb; d text := to_char(now() at time zone 'Asia/Baghdad', 'YYYY-MM-DD');
  now_ms bigint := (extract(epoch from now())*1000)::bigint; r float := random(); pz text; v int := 0; c text := null;
  alpha text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; k int; cap bigint; given bigint; s public.spins; slot int; w jsonb;
begin
  if me is null or public.is_banned_phone(me) then return jsonb_build_object('err','auth'); end if;
  select coalesce(data->'cfg','{}'::jsonb) into cfg from public.settings where id = 'main';
  if cfg->>'spinOff' in ('1','true') then return jsonb_build_object('err','off'); end if;
  select * into s from public.spins where phone = me and day = d;
  if found then return jsonb_build_object('err','done','prize',s.prize,'val',s.val,'code',s.code); end if;
  -- weights (%): 5% 30, 10% 22, 15% 13, 20% 8, 50% 1, 90% 0.2, 250 IQD 5, nothing 20.8
  if r < 0.30 then pz := 'pct'; v := 5; slot := 1;
  elsif r < 0.52 then pz := 'pct'; v := 10; slot := 2;
  elsif r < 0.65 then pz := 'pct'; v := 15; slot := 3;
  elsif r < 0.73 then pz := 'pct'; v := 20; slot := 4;
  elsif r < 0.74 then pz := 'pct'; v := 50; slot := 5;
  elsif r < 0.742 then pz := 'pct'; v := 90; slot := 6;
  elsif r < 0.792 then pz := 'wallet'; v := 250; slot := 7;
  else pz := 'none'; v := 0; slot := 0; end if;
  if pz = 'wallet' then
    cap := coalesce(nullif(cfg->>'spinCap','')::bigint, 5000);
    perform pg_advisory_xact_lock(hashtext('spin_wallet'));
    select coalesce(sum(val),0) into given from public.spins where prize = 'wallet' and day = d;
    if given + v > cap then pz := 'pct'; v := 5; slot := 1; end if;
  end if;
  if pz = 'pct' then
    c := 'EJV-'; for k in 1..6 loop c := c || substr(alpha, 1 + floor(random()*length(alpha))::int, 1); end loop;
  end if;
  begin
    insert into public.spins(phone, day, prize, val, code) values (me, d, pz, v, c);
  exception when unique_violation then
    select * into s from public.spins where phone = me and day = d;
    return jsonb_build_object('err','done','prize',s.prize,'val',s.val,'code',s.code);
  end;
  if pz = 'pct' then insert into public.vid_codes(code, phone, pct, exp) values (c, me, v, now_ms + 3*86400000); end if;
  if pz = 'wallet' then
    w := public._wallet_credit(me, v, 'spin:' || me || ':' || d, 'جائزة عجلة الحظ');
    if (w->>'ok') = '1' then insert into public.notifs(id, data) values (gen_random_uuid()::text, jsonb_build_object('k','wt','to',me,'from','support','pid','','t',v::text,'ts',now_ms)); end if;
  end if;
  return jsonb_build_object('ok',1,'prize',pz,'val',v,'code',c,'slot',slot,'exp', case when pz='pct' then now_ms + 3*86400000 end);
end $$;

create or replace function public.spin_today() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('done',1,'prize',prize,'val',val,'code',code) from public.spins
    where phone = public.my_phone() and day = to_char(now() at time zone 'Asia/Baghdad', 'YYYY-MM-DD')), '{}'::jsonb)
$$;

create or replace function public.spin_admin() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_staff() then return jsonb_build_object('err','auth'); end if;
  return jsonb_build_object('ok',1,
    'today', (select count(*) from public.spins where day = to_char(now() at time zone 'Asia/Baghdad', 'YYYY-MM-DD')),
    'paid', (select coalesce(sum(val),0) from public.spins where prize = 'wallet'),
    'rows', coalesce((select jsonb_agg(to_jsonb(x)) from (select phone, day, prize, val, ts from public.spins where prize <> 'none' order by ts desc limit 100) x), '[]'::jsonb));
end $$;

revoke all on function public.spin_play(), public.spin_today(), public.spin_admin() from public, anon;
grant execute on function public.spin_play(), public.spin_today(), public.spin_admin() to authenticated;
