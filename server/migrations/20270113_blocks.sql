-- User blocking: one row per (who blocked, who is blocked). Private: only reachable through the two functions below and the push function.
-- Applied to production.
create table if not exists public.blocks (
  phone text not null, blocked text not null, ts timestamptz not null default now(),
  primary key (phone, blocked)
);
alter table public.blocks enable row level security;
revoke all on public.blocks from anon, authenticated;

create or replace function public.block_set(p_phone text, p_on boolean) returns boolean
language plpgsql security definer set search_path to 'public' as $f$
declare me text := public.my_phone();
begin
  if me is null or p_phone is null or p_phone !~ '^07[0-9]{9}$' or p_phone = me then return false; end if;
  if coalesce(p_on, false) then
    if (select count(*) from public.blocks where phone = me) >= 1000 then return false; end if;
    insert into public.blocks(phone, blocked) values (me, p_phone) on conflict do nothing;
  else
    delete from public.blocks where phone = me and blocked = p_phone;
  end if;
  return true;
end $f$;

create or replace function public.block_list() returns jsonb
language sql stable security definer set search_path to 'public' as $f$
  select coalesce(jsonb_agg(blocked order by ts), '[]'::jsonb) from public.blocks where phone = public.my_phone()
$f$;

revoke all on function public.block_set(text, boolean), public.block_list() from public, anon;
grant execute on function public.block_set(text, boolean), public.block_list() to authenticated;

-- Account deletion also removes the person's blocks and notification subscriptions.
create or replace function public.purge_phone(o text) returns void
language plpgsql security definer set search_path to 'public' as $function$
begin
  delete from public.props where data->>'owner' = o;
  delete from public.notifs where data->>'to' = o or data->>'from' = o;
  delete from public.ratings where data->>'u' = o;
  delete from public.msgs where data->>'th' = o;
  delete from public.dms where data->>'a' = o or data->>'b' = o;
  delete from public.activity where data->>'p' = o;
  delete from public.blocks where phone = o or blocked = o;
  delete from public.push_subs where phone = o;
  update public.profiles set data = jsonb_set(data, '{fl}', (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements_text(data->'fl') x where x <> o)) where data->'fl' ? o;
end $function$;
