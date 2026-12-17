// Optional offline integration test for the delivery tables and RPCs. Install @electric-sql/pglite in a scratch
// directory and run: NODE_PATH=<scratch>/node_modules node tests/dlv_sql.mjs
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
const { PGlite } = createRequire(import.meta.url)('@electric-sql/pglite');
const sql = f => readFileSync(new URL('../server/migrations/' + f, import.meta.url), 'utf8');
const db = new PGlite();
let n = 0;
const ok = (c, m) => { assert.ok(c, m); n++; };
const eq = (a, b, m) => { assert.deepEqual(a, b, m); n++; };

// Stand-ins for the helpers that exist in production (my_phone/is_staff read the signed-in profile there).
await db.exec(`create role anon; create role authenticated; create role service_role;
create function public.ji(v jsonb) returns int language sql immutable as $$ select case when v is null then 0 when jsonb_typeof(v) = 'number' then (v::text)::numeric::int when v::text in ('true','"1"') then 1 else 0 end $$;
create function public.my_phone() returns text language sql stable as $$ select nullif(current_setting('test.phone', true), '') $$;
create function public.is_staff() returns boolean language sql stable as $$ select coalesce(current_setting('test.staff', true), '') = '1' $$;
create function public.is_service() returns boolean language sql stable as $$ select coalesce(current_setting('test.service', true), '') = '1' $$;
grant usage on schema public to anon, authenticated, service_role;`);
await db.exec(sql('20270103_dlv_providers.sql'));

async function as(role, phone, fn, staff = false) {
  await db.query("select set_config('test.phone', $1, false), set_config('test.staff', $2, false)", [phone || '', staff ? '1' : '']);
  await db.exec('set role ' + role);
  try { return await fn(); } finally { await db.exec('reset role'); }
}
const row = async id => (await db.query('select data from public.dlv_providers where id = $1', [id])).rows[0]?.data;
const P = (o = {}) => ({ n: 'مي الصفا', ks: ['water'], ar: ['القلعة', 'عرفة'], la: 35.46, lo: 44.39, h24: 0, hf: '08:00', ht: '22:00', wa: '07701234567',
  fee: 500, pr: [{ k: 'water', n: 'جالون 20 لتر', p: 1500, u: 'جالون' }], ...o });
const ins = (phone, id, d) => as('authenticated', phone, () => db.query('insert into public.dlv_providers(id, data) values ($1, $2)', [id, d]));
const upd = (phone, id, d) => as('authenticated', phone, () => db.query('update public.dlv_providers set data = $2 where id = $1', [id, d]));
const A = '07711111111', B = '07722222222';

// insert by owner: server owns approval, availability, rating
await ins(A, A, P({ ok: 1, pd: 0, on: 1, rt: { n: 99, s: 495 }, jobs: 50 }));
let d = await row(A);
eq([d.ok, d.pd, d.on, d.rt.n, d.jobs, d.u], [0, 1, 0, 0, 0, A], 'insert forces ok=0 pd=1 on=0 and zero rating');

// insert with an id that is not the caller's phone is dropped
await ins(A, B, P());
eq(await row(B), undefined, 'insert with foreign id is rejected');

// owner cannot grant themselves approval, rating or jobs
await upd(A, A, { ...d, ok: 1, pd: 0, on: 1, rt: { n: 9, s: 45 }, jobs: 77 });
d = await row(A);
eq([d.ok, d.pd, d.on, d.rt.n, d.jobs], [0, 1, 0, 0, 0], 'owner cannot set ok/on/rt/jobs');

// staff approves; then the owner may switch availability on
await as('authenticated', '07700000000', () => db.query("update public.dlv_providers set data = data || '{\"ok\":1,\"pd\":0}'::jsonb where id = $1", [A]), true);
d = await row(A);
eq([d.ok, d.pd], [1, 0], 'staff can approve');
await upd(A, A, { ...d, on: 1 });
eq((await row(A)).on, 1, 'approved owner can switch on');

// approval needs products and areas
await ins(B, B, P());
for (const bad of [{ pr: [] }, { ar: [] }]) {
  await as('authenticated', '07700000000', () => db.query("update public.dlv_providers set data = data || $2::jsonb where id = $1", [B, { ...bad, ok: 1, pd: 0 }]), true);
  eq((await row(B)).ok, 0, 'staff approval with empty ' + Object.keys(bad)[0] + ' is rejected');
}

// editing name, kinds, areas or products sends an approved provider back to review
for (const edit of [{ n: 'اسم جديد' }, { ks: ['water', 'gas'] }, { ar: ['القلعة'] }, { pr: [{ k: 'water', n: 'قنينة', p: 500, u: 'قنينة' }] }]) {
  await as('authenticated', '07700000000', () => db.query("update public.dlv_providers set data = data || '{\"ok\":1,\"pd\":0,\"on\":1}'::jsonb where id = $1", [A]), true);
  await upd(A, A, { ...(await row(A)), ...edit });
  d = await row(A);
  eq([d.ok, d.pd, d.on], [0, 1, 0], 'editing ' + Object.keys(edit)[0] + ' returns provider to review');
}

// phone and hours edits do not need a new review
await as('authenticated', '07700000000', () => db.query("update public.dlv_providers set data = data || '{\"ok\":1,\"pd\":0}'::jsonb where id = $1", [A]), true);
await upd(A, A, { ...(await row(A)), hf: '09:00', fee: 750 });
d = await row(A);
eq([d.ok, d.hf, d.fee], [1, '09:00', 750], 'hours and fee edits keep approval');

// anonymous visitors see approved providers only; owners see their own pending row
eq((await as('anon', '', () => db.query('select id from public.dlv_providers'))).rows.map(r => r.id), [A], 'anon sees approved only');
eq((await as('authenticated', B, () => db.query('select id from public.dlv_providers order by id'))).rows.map(r => r.id), [A, B], 'owner also sees own pending row');
await as('anon', '', async () => { await assert.rejects(db.query("insert into public.dlv_providers(id, data) values ('x', '{}')"), /row-level security|permission denied/); }); n++;

// input cleaning
await ins('07733333333', '07733333333', P({
  ks: ['water', 'x'], fee: 9e9, wa: 'abc', hf: '25:99', ar: ['القلعة', 'القلعة', ' ', 'ح'.repeat(200)],
  pr: [{ k: 'water', n: 'سالب', p: -5 }, { k: 'water', n: 'ضخم', p: 9e9 }, { k: 'x', n: 'نوع غلط', p: 10 }, { k: 'gas', n: 'جيم', p: 7000, u: 'جيم' }, ...Array.from({ length: 30 }, (_, i) => ({ k: 'water', n: 'م' + i, p: 100 }))] }));
d = await row('07733333333');
eq(d.ks, ['water'], 'unknown kinds dropped');
eq(d.fee, 50000, 'fee capped');
eq([d.wa, d.hf], ['', ''], 'bad phone and time dropped');
eq(d.ar.length, 2, 'blank and duplicate areas dropped');
ok(d.ar.every(a => a.length <= 40), 'long area truncated');
ok(d.pr.length === 20 && d.pr[0].n === 'جيم' && d.pr.every(p => p.p >= 0 && p.p <= 1000000 && ['water', 'gas'].includes(p.k)), 'bad products dropped and list capped at 20');

await db.close();
console.log(`${n}/${n}`);
