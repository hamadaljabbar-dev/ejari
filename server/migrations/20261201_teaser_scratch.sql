-- «نزلني» launch teaser, part 2 (applied 2026-12-01)
-- 1) fixed office code EJARI26 (case-insensitive) always grants early access, besides the admin-set tzCode
-- 2) scratch cards: a correct guess issues one random code per phone (NZxxxxxx);
--    on reveal day the admin draws N random winners once; users redeem their own code to see won/lost.
--    teaser_cards has RLS on and no policies: reachable only through these security-definer RPCs.

CREATE OR REPLACE FUNCTION public.teaser_ea(code text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
declare ph text := public.my_phone(); real text; c text := upper(btrim(coalesce(code,'')));
begin
  if ph is null then return false; end if;
  delete from public.promo_try where at < now() - interval '1 day';
  if (select count(*) from public.promo_try where phone=ph and at > now() - interval '1 hour') >= 10 then return false; end if;
  select upper(btrim(coalesce(data->>'tzCode',''))) into real from public.secret where id='main';
  if c = '' or (c <> 'EJARI26' and c is distinct from nullif(real,'')) then insert into public.promo_try(phone) values (ph); return false; end if;
  perform set_config('ejari.sys','1',true);
  update public.profiles set data = data || '{"ea":1}'::jsonb where phone = ph;
  perform set_config('ejari.sys','',true);
  return true;
end $function$;

create table if not exists public.teaser_cards(
  phone text primary key,
  code text unique not null,
  win boolean,
  at timestamptz not null default now(),
  red_at timestamptz
);
alter table public.teaser_cards enable row level security;
revoke all on public.teaser_cards from anon, authenticated;

create or replace function public.tz_card(ph text) returns text
language plpgsql security definer set search_path to 'public' as $$
declare c text; al text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; b bytea; i int;
begin
  select code into c from public.teaser_cards where phone = ph;
  if c is not null then return c; end if;
  loop
    b := extensions.gen_random_bytes(6); c := 'NZ';
    for i in 0..5 loop c := c || substr(al, (get_byte(b,i) % 32) + 1, 1); end loop;
    begin
      insert into public.teaser_cards(phone, code) values (ph, c);
      return c;
    exception when unique_violation then
      select code into c from public.teaser_cards where phone = ph;
      if c is not null then return c; end if;
    end;
  end loop;
end $$;
revoke all on function public.tz_card(text) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.teaser_guess(g text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
declare ph text := public.my_phone(); ans text; ok boolean := false; n int; rk int; cfg jsonb;
begin
  if ph is null then return jsonb_build_object('error','auth'); end if;
  select data->'cfg'->'teaser' into cfg from public.settings where id='main';
  if cfg is null or public.ji(cfg->'on') <> 1 then return jsonb_build_object('error','off'); end if;
  select (data->>'tz')::int into rk from public.profiles where phone = ph;
  if rk is not null then return jsonb_build_object('ok',true,'rank',rk,'code',public.tz_card(ph),'again',true); end if;
  select count(*) into n from public.teaser_guesses where phone = ph and ts > now() - interval '1 day';
  if n >= 10 then return jsonb_build_object('error','rate'); end if;
  if length(coalesce(g,'')) between 1 and 40 then
    select data->>'tzAns' into ans from public.secret where id='main';
    select exists(select 1 from unnest(string_to_array(coalesce(ans,''), ',')) a where public.tz_norm(a) <> '' and public.tz_norm(a) = public.tz_norm(g)) into ok;
  end if;
  insert into public.teaser_guesses(phone, guess, ok) values (ph, left(coalesce(g,''),40), ok);
  if not ok then return jsonb_build_object('ok',false,'left',greatest(0, 9-n)); end if;
  perform pg_advisory_xact_lock(hashtext('teaser_rank'));
  select count(*)+1 into rk from public.profiles where data ? 'tz';
  perform set_config('ejari.sys','1',true);
  update public.profiles set data = data || jsonb_build_object('tz', rk) where phone = ph;
  perform set_config('ejari.sys','',true);
  return jsonb_build_object('ok',true,'rank',rk,'code',public.tz_card(ph));
end $function$;

create or replace function public.teaser_my() returns jsonb
language sql stable security definer set search_path to 'public' as $$
  select coalesce((select jsonb_build_object('code',code,'red',red_at is not null,'win',case when red_at is not null then win end)
    from public.teaser_cards where phone = public.my_phone()), '{}'::jsonb)
$$;

create or replace function public.teaser_draw(n int) returns int
language plpgsql security definer set search_path to 'public' as $$
declare k int;
begin
  if not public.is_admin() then raise exception 'forbidden'; end if;
  perform pg_advisory_xact_lock(hashtext('teaser_draw'));
  if exists(select 1 from public.teaser_cards where win is not null) then
    select count(*) into k from public.teaser_cards where win; return k;
  end if;
  update public.teaser_cards set win = false;
  update public.teaser_cards set win = true where phone in (select phone from public.teaser_cards order by random() limit greatest(0, coalesce(n,0)));
  select count(*) into k from public.teaser_cards where win; return k;
end $$;

create or replace function public.teaser_redeem(code text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare ph text := public.my_phone(); r public.teaser_cards; c text := upper(regexp_replace(coalesce(code,''),'[^A-Za-z0-9]','','g'));
begin
  if ph is null then return jsonb_build_object('st','auth'); end if;
  delete from public.promo_try where at < now() - interval '1 day';
  if (select count(*) from public.promo_try where phone=ph and at > now() - interval '1 hour') >= 10 then return jsonb_build_object('st','rate'); end if;
  select * into r from public.teaser_cards where phone = ph;
  if r.phone is null or r.code <> c then insert into public.promo_try(phone) values (ph); return jsonb_build_object('st','bad'); end if;
  if r.win is null then return jsonb_build_object('st','wait'); end if;
  update public.teaser_cards set red_at = coalesce(red_at, now()) where phone = ph;
  return jsonb_build_object('st', case when r.win then 'won' else 'lost' end);
end $$;

create or replace function public.teaser_winners() returns jsonb
language sql stable security definer set search_path to 'public' as $$
  select case when public.is_admin() then jsonb_build_object(
    'cards', (select count(*) from public.teaser_cards),
    'drawn', exists(select 1 from public.teaser_cards where win is not null),
    'list', coalesce((select jsonb_agg(jsonb_build_object('phone',t.phone,'code',t.code,'red',t.red_at is not null,'name',p.data->>'name') order by t.red_at nulls last, t.phone)
       from public.teaser_cards t left join public.profiles p on p.phone=t.phone where t.win), '[]'::jsonb))
  else null end
$$;

revoke all on function public.teaser_my(), public.teaser_draw(int), public.teaser_redeem(text), public.teaser_winners() from public, anon;
grant execute on function public.teaser_my(), public.teaser_draw(int), public.teaser_redeem(text), public.teaser_winners() to authenticated;
