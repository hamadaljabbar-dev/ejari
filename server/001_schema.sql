-- EJARI schema: every collection is a table of (id, data jsonb) so the app keeps its object shapes;
-- security lives in RLS policies plus BEFORE triggers that protect sensitive fields.

create extension if not exists pgcrypto;

-- true for the service role key and for SQL run by the project owner (no JWT); false for app users even inside security-definer code
create or replace function public.is_service() returns boolean language sql stable as
$$ select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb->>'role', 'service_role') = 'service_role' $$;
-- tolerant 0/1 reader for flags stored in json (1, true, "1")
create or replace function public.ji(v jsonb) returns int language sql immutable as
$$ select case when v is null then 0 when jsonb_typeof(v) = 'number' then (v::text)::numeric::int when v::text in ('true','"1"') then 1 else 0 end $$;

create sequence if not exists public.uid_seq start 100001;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  phone text unique not null,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
create unique index profiles_un_idx on public.profiles (lower(data->>'un')) where coalesce(data->>'un','') <> '';

create table public.props   (id text primary key, owner_id uuid default auth.uid() references auth.users(id) on delete cascade, data jsonb not null, created_at timestamptz default now(), updated_at timestamptz default now());
create table public.notifs  (id text primary key, data jsonb not null, created_at timestamptz default now());
create table public.ratings (id text primary key, data jsonb not null, updated_at timestamptz default now());
create table public.msgs    (id text primary key, data jsonb not null, created_at timestamptz default now());
create table public.dms     (id text primary key, data jsonb not null, created_at timestamptz default now());
create table public.pays    (id text primary key, data jsonb not null, created_at timestamptz default now());
create table public.vip_ads (id text primary key, data jsonb not null, created_at timestamptz default now());
create table public.settings(id text primary key, data jsonb not null, updated_at timestamptz default now());
create table public.secret  (id text primary key, data jsonb not null);
create table public.logs    (id text primary key, data jsonb not null, created_at timestamptz default now());
create table public.activity(id text primary key, data jsonb not null);

create index props_owner_idx on public.props ((data->>'owner'));
create index notifs_to_idx on public.notifs ((data->>'to'));
create index notifs_from_idx on public.notifs ((data->>'from'));
create index msgs_th_idx on public.msgs ((data->>'th'));
create index dms_a_idx on public.dms ((data->>'a'));
create index dms_b_idx on public.dms ((data->>'b'));
create index pays_user_idx on public.pays ((data->>'user'));

-- ---------- helpers (security definer so policies can read profiles without recursion)
create or replace function public.my_phone() returns text language sql stable security definer set search_path = public as
$$ select phone from public.profiles where id = auth.uid() and public.ji(data->'ban') = 0 $$;
create or replace function public.my_role() returns text language sql stable security definer set search_path = public as
$$ select data->>'role' from public.profiles where id = auth.uid() and public.ji(data->'ban') = 0 $$;
create or replace function public.is_staff() returns boolean language sql stable security definer set search_path = public as
$$ select coalesce(public.my_role() in ('admin','cs'), false) $$;
create or replace function public.is_admin() returns boolean language sql stable security definer set search_path = public as
$$ select coalesce(public.my_role() = 'admin', false) $$;


-- ---------- protection triggers
create or replace function public.profiles_guard() returns trigger language plpgsql security definer set search_path = public as $$
declare caller_role text := public.my_role();
begin
  if public.is_service() then new.updated_at := now(); return new; end if;
  new.phone := old.phone;
  if new.id = auth.uid() then
    -- own profile: cannot change role, ban, uid, phone; credit can only go down
    new.data := new.data || jsonb_build_object(
      'phone', old.phone, 'role', old.data->'role', 'ban', coalesce(old.data->'ban','0'::jsonb), 'uid', old.data->'uid',
      'credit', to_jsonb(least(public.ji(new.data->'credit'), public.ji(old.data->'credit')))));
  elsif caller_role = 'cs' then
    if old.data->>'role' = 'admin' then return old; end if;
    new.data := old.data || jsonb_build_object('ban', coalesce(new.data->'ban','0'::jsonb));
  elsif caller_role = 'admin' then
    if old.data->>'role' = 'admin' or new.data->>'role' not in ('user','cs') then
      new.data := new.data || jsonb_build_object('role', old.data->'role');
    end if;
    new.data := new.data || jsonb_build_object('phone', old.phone, 'uid', old.data->'uid');
  else
    return old;
  end if;
  new.updated_at := now();
  return new;
end $$;
create trigger profiles_guard before update on public.profiles for each row execute function public.profiles_guard();

create or replace function public.props_guard() returns trigger language plpgsql security definer set search_path = public as $$
declare me text := public.my_phone(); orj int; opd int;
begin
  if public.is_service() or public.is_staff() then
    if tg_op = 'UPDATE' then new.owner_id := old.owner_id; end if;
    new.updated_at := now(); return new;
  end if;
  if tg_op = 'INSERT' then
    new.owner_id := auth.uid();
    new.data := new.data || jsonb_build_object('owner', me, 'ok', 0, 'pd', 1, 'rj', 0);
  else
    new.id := old.id; new.owner_id := old.owner_id;
    orj := public.ji(old.data->'rj'); opd := public.ji(old.data->'pd');
    new.data := new.data || jsonb_build_object(
      'owner', old.data->'owner', 'ok', coalesce(old.data->'ok','0'::jsonb),
      'rj', case when orj = 1 and new.data ? 'rj' and public.ji(new.data->'rj') = 0 then 0 else orj end,
      'pd', case when orj = 1 and public.ji(new.data->'pd') = 1 then 1 else opd end,
      'rr', case when orj = 1 and public.ji(new.data->'pd') = 1 then '""'::jsonb else coalesce(old.data->'rr','""'::jsonb) end);
  end if;
  new.updated_at := now();
  return new;
end $$;
create trigger props_guard before insert or update on public.props for each row execute function public.props_guard();

-- notifications: senders cannot pretend to be someone else
create or replace function public.notifs_guard() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.is_service() or public.is_staff() then return new; end if;
  new.data := new.data || jsonb_build_object('from', public.my_phone());
  return new;
end $$;
create trigger notifs_guard before insert on public.notifs for each row execute function public.notifs_guard();

create or replace function public.msgs_guard() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.is_staff() then new.data := new.data || jsonb_build_object('f','a','by', public.my_phone());
  else new.data := (new.data - 'by') || jsonb_build_object('f','u','th', public.my_phone()); end if;
  return new;
end $$;
create trigger msgs_guard before insert on public.msgs for each row execute function public.msgs_guard();

-- ---------- RLS
alter table public.profiles enable row level security;
alter table public.props    enable row level security;
alter table public.notifs   enable row level security;
alter table public.ratings  enable row level security;
alter table public.msgs     enable row level security;
alter table public.dms      enable row level security;
alter table public.pays     enable row level security;
alter table public.vip_ads  enable row level security;
alter table public.settings enable row level security;
alter table public.secret   enable row level security;
alter table public.logs     enable row level security;
alter table public.activity enable row level security;

create policy profiles_read  on public.profiles for select using (true);
create policy profiles_write on public.profiles for update to authenticated using (id = auth.uid() or public.is_staff());

create policy props_read   on public.props for select using (public.ji(data->'ok') = 1 or owner_id = auth.uid() or public.is_staff());
create policy props_insert on public.props for insert to authenticated with check (public.my_phone() is not null);
create policy props_update on public.props for update to authenticated using ((owner_id = auth.uid() and public.my_phone() is not null) or public.is_staff());
create policy props_delete on public.props for delete to authenticated using (owner_id = auth.uid() or public.is_admin());

create policy notifs_read   on public.notifs for select to authenticated using (data->>'to' = public.my_phone() or data->>'from' = public.my_phone() or (public.is_staff() and data->>'from' = 'support'));
create policy notifs_insert on public.notifs for insert to authenticated with check (public.my_phone() is not null);
create policy notifs_delete on public.notifs for delete to authenticated using (data->>'to' = public.my_phone() or data->>'from' = public.my_phone());

create policy ratings_read  on public.ratings for select using (true);
create policy ratings_ins   on public.ratings for insert to authenticated with check (data->>'u' = public.my_phone());
create policy ratings_upd   on public.ratings for update to authenticated using (data->>'u' = public.my_phone()) with check (data->>'u' = public.my_phone());

create policy msgs_read   on public.msgs for select to authenticated using (data->>'th' = public.my_phone() or public.is_staff());
create policy msgs_insert on public.msgs for insert to authenticated with check (public.my_phone() is not null);

create policy dms_read   on public.dms for select to authenticated using (data->>'a' = public.my_phone() or data->>'b' = public.my_phone());
create policy dms_insert on public.dms for insert to authenticated with check (data->>'f' = public.my_phone() and (data->>'a' = public.my_phone() or data->>'b' = public.my_phone()));

create policy pays_read   on public.pays for select to authenticated using (data->>'user' = public.my_phone() or public.is_admin());
create policy pays_insert on public.pays for insert to authenticated with check (data->>'user' = public.my_phone());

create policy vip_read   on public.vip_ads for select using (true);
create policy vip_insert on public.vip_ads for insert to authenticated with check (public.my_phone() is not null);
create policy vip_admin  on public.vip_ads for update to authenticated using (public.is_admin());
create policy vip_del    on public.vip_ads for delete to authenticated using (public.is_admin());

create policy settings_read  on public.settings for select using (true);
create policy settings_ins   on public.settings for insert to authenticated with check (public.is_admin());
create policy settings_upd   on public.settings for update to authenticated using (public.is_admin());
create policy secret_admin   on public.secret for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy logs_read   on public.logs for select to authenticated using (public.is_admin());
create policy logs_insert on public.logs for insert to authenticated with check (public.is_staff());

create policy act_read   on public.activity for select to authenticated using (data->>'p' = public.my_phone() or public.is_admin());
create policy act_insert on public.activity for insert to authenticated with check (data->>'p' = public.my_phone());

-- ---------- RPCs
create or replace function public.check_promo(code text) returns boolean language sql stable security definer set search_path = public as
$$ select coalesce((select data->>'promo' from public.secret where id = 'main'), '') <> '' and code = (select data->>'promo' from public.secret where id = 'main') $$;

-- used by the auth edge function only (service role)
create or replace function public.next_uid() returns bigint language sql security definer set search_path = public as $$ select nextval('public.uid_seq') $$;

create or replace function public.migrate_phone(o text, n text) returns void language plpgsql security definer set search_path = public as $$
begin
  update public.profiles set phone = n, data = data || jsonb_build_object('phone', n) where phone = o;
  update public.profiles set data = jsonb_set(data, '{fl}', (select coalesce(jsonb_agg(case when x = o then n else x end), '[]'::jsonb) from jsonb_array_elements_text(data->'fl') x)) where data->'fl' ? o;
  update public.props set data = data || jsonb_build_object('owner', n) where data->>'owner' = o;
  update public.props set data = data || jsonb_build_object('phone', n) where data->>'phone' = o;
  update public.notifs set data = data || jsonb_build_object('to', n) where data->>'to' = o;
  update public.notifs set data = data || jsonb_build_object('from', n) where data->>'from' = o;
  update public.ratings set data = data || jsonb_build_object('u', n) where data->>'u' = o;
  update public.msgs set data = data || jsonb_build_object('th', n) where data->>'th' = o;
  update public.msgs set data = data || jsonb_build_object('by', n) where data->>'by' = o;
  update public.dms set data = data || jsonb_build_object('f', n) where data->>'f' = o;
  update public.dms set data = data || jsonb_build_object('a', n) where data->>'a' = o;
  update public.dms set data = data || jsonb_build_object('b', n, 'k', split_part(data->>'k','|',1) || '|' || n) where data->>'b' = o;
  update public.pays set data = data || jsonb_build_object('user', n) where data->>'user' = o;
  update public.activity set data = data || jsonb_build_object('p', n) where data->>'p' = o;
  update public.logs set data = data || jsonb_build_object('by', n) where data->>'by' = o;
  update public.logs set data = data || jsonb_build_object('u', n) where data->>'u' = o;
end $$;

create or replace function public.purge_phone(o text) returns void language plpgsql security definer set search_path = public as $$
begin
  delete from public.props where data->>'owner' = o;
  delete from public.notifs where data->>'to' = o or data->>'from' = o;
  delete from public.ratings where data->>'u' = o;
  delete from public.msgs where data->>'th' = o;
  delete from public.dms where data->>'a' = o or data->>'b' = o;
  delete from public.activity where data->>'p' = o;
  update public.profiles set data = jsonb_set(data, '{fl}', (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements_text(data->'fl') x where x <> o)) where data->'fl' ? o;
end $$;

revoke execute on function public.next_uid() from public, anon, authenticated;
revoke execute on function public.migrate_phone(text, text) from public, anon, authenticated;
revoke execute on function public.purge_phone(text) from public, anon, authenticated;

-- ---------- default settings
insert into public.settings (id, data) values ('main', jsonb_build_object(
  'cfg', jsonb_build_object('contact', '07705020400'),
  'banners', jsonb_build_array('', '', '', '', '', ''),
  'guide', E'1) سجّل حساب برقم هاتفك وكلمة سر.\n2) ابحث أو اختر قسماً من الأعلى.\n3) افتح العقار لرؤية الصور والخريطة والاتصال بالمالك.\n4) لنشر عقارك: اضغط + واملأ المعلومات، ويظهر بعد موافقة خدمة العملاء.\n5) للمساعدة اضغط زر الدردشة الأصفر.',
  'movers', '[]'::jsonb, 'adv', '[]'::jsonb, 'sales', '07705020400'));
insert into public.secret (id, data) values ('main', '{"promo":""}'::jsonb);

-- ---------- realtime
alter publication supabase_realtime add table public.props, public.notifs, public.msgs, public.dms, public.profiles, public.ratings, public.settings, public.vip_ads;
