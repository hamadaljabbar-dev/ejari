// Optional offline test for the retention job gc_old(). Install @electric-sql/pglite in a scratch directory and run:
// NODE_PATH=<scratch>/node_modules node tests/gc_sql.mjs
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
const { PGlite } = createRequire(import.meta.url)('@electric-sql/pglite');
const db = new PGlite();
let n = 0;
const eq = (a, b, m) => { assert.deepEqual(a, b, m); n++; };
await db.exec(`create role anon; create role authenticated;
create table public.errlog (id bigserial primary key, ts timestamptz default now(), msg text);
create table public.login_fail (id text primary key, at timestamptz default now());
create table public.notifs (id text primary key, data jsonb, created_at timestamptz default now());
create table public.logs (id text primary key, data jsonb, created_at timestamptz default now());
create table public.promo_try (id bigserial primary key, at timestamptz default now());
create table public.track_seen (pid text, k text, day date, who text);
create table public.ai_usage (id text primary key, n int);`);
const sql = readFileSync(new URL('../server/migrations/20270106_scale_hardening.sql', import.meta.url), 'utf8');
// pg_cron and the production indexes are not available here: run only the cache table and the retention function
const part = sql.split('-- [indexes]')[0] + sql.split('-- [/indexes]')[1];
await db.exec(part.replace(/select cron\.schedule[^;]*;/i, ''));
await db.exec(`
insert into public.errlog(ts,msg) values (now() - interval '31 days','old'), (now() - interval '2 days','new');
insert into public.login_fail(id,at) values ('a', now() - interval '8 days'), ('b', now());
insert into public.notifs(id,created_at) values ('a', now() - interval '61 days'), ('b', now() - interval '10 days');
insert into public.logs(id,created_at) values ('a', now() - interval '181 days'), ('b', now() - interval '100 days');
insert into public.promo_try(at) values (now() - interval '31 days'), (now());
insert into public.track_seen(pid,k,day,who) values ('p','v', current_date - 61, 'x'), ('p','v', current_date - 1, 'y');
insert into public.ai_usage(id,n) values ('u1|' || (current_date - 20)::text || '|desc', 3), ('u1|' || current_date::text || '|desc', 2), ('weird-id', 1);
insert into public.ai_cache(k,v,ts) values ('old','x', now() - interval '31 days'), ('new','y', now());`);
await db.exec('select public.gc_old()');
const ids = async (q) => (await db.query(q)).rows.map(r => Object.values(r)[0]);
eq(await ids('select msg from public.errlog'), ['new'], 'errlog keeps 30 days');
eq(await ids('select id from public.login_fail'), ['b'], 'login_fail keeps 7 days');
eq(await ids('select id from public.notifs'), ['b'], 'notifs keeps 60 days');
eq(await ids('select id from public.logs order by id'), ['b'], 'logs keeps 180 days');
eq((await db.query('select count(*)::int c from public.promo_try')).rows[0].c, 1, 'promo_try keeps 30 days');
eq((await db.query('select count(*)::int c from public.track_seen')).rows[0].c, 1, 'track_seen keeps 60 days');
eq((await ids('select id from public.ai_usage order by id')).length, 2, 'ai_usage drops old days, keeps today and malformed ids');
eq(await ids('select k from public.ai_cache'), ['new'], 'ai_cache keeps 30 days');
await db.exec('select public.gc_old()');
eq((await db.query('select count(*)::int c from public.notifs')).rows[0].c, 1, 'running twice is harmless');
const priv = (await db.query("select has_function_privilege('anon','public.gc_old()','execute') a, has_function_privilege('authenticated','public.gc_old()','execute') b")).rows[0];
eq([priv.a, priv.b], [false, false], 'only the database owner may run the job');
console.log(n + ' assertions passed');
