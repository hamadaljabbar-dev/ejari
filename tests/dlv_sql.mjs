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
await db.exec("create table public.notifs (id text primary key, data jsonb not null)");
await db.exec(sql('20270103_dlv_providers.sql'));
await db.exec(sql('20270103_dlv_orders.sql'));
await db.exec(sql('20270108_grocery.sql'));
await db.exec(sql('20270109_kerosene.sql'));
await db.exec(sql('20270112_dlv_contact.sql'));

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

// editing name, kinds or areas sends an approved provider back to review (product edits do not)
for (const edit of [{ n: 'اسم جديد' }, { ks: ['water', 'gas'] }, { ar: ['القلعة'] }]) {
  await as('authenticated', '07700000000', () => db.query("update public.dlv_providers set data = data || '{\"ok\":1,\"pd\":0,\"on\":1}'::jsonb where id = $1", [A]), true);
  await upd(A, A, { ...(await row(A)), ...edit });
  d = await row(A);
  eq([d.ok, d.pd, d.on], [0, 1, 0], 'editing ' + Object.keys(edit)[0] + ' returns provider to review');
}

await as('authenticated', '07700000000', () => db.query("update public.dlv_providers set data = data || '{\"ok\":1,\"pd\":0}'::jsonb where id = $1", [A]), true);
await upd(A, A, { ...(await row(A)), pr: [{ k: 'water', n: 'قنينة', p: 500, u: 'قنينة' }] });
eq((await row(A)).ok, 1, 'editing products keeps an approved provider approved');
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

// ---- orders: dlv_order ----
const C = '07744444444', U = '07755555555', V = '07766666666';
await ins(C, C, P({ ks: ['water'], pr: [{ k: 'water', n: 'جالون 20 لتر', p: 1500, u: 'جالون' }, { k: 'gas', n: 'جيم', p: 7000, u: 'جيم' }, { k: 'water', n: 'قنينة', p: 500, u: 'قنينة' }] }));
const staffSet = (id, patch) => as('authenticated', '07700000000', () => db.query('update public.dlv_providers set data = data || $2::jsonb where id = $1', [id, patch]), true);
await staffSet(C, { ok: 1, pd: 0 });
await upd(C, C, { ...(await row(C)), on: 1 });
eq((await row(C)).on, 1, 'order provider is approved and open');
const order = (phone, prov, items, o = {}) => as('authenticated', phone, async () => (await db.query('select public.dlv_order($1, $2::jsonb, $3, $4, $5, $6, $7, $8, $9, $10) id',
  [prov, JSON.stringify(items), o.area ?? 'القلعة', o.note ?? 'قرب الجامع', o.la === undefined ? 35.46 : o.la, o.lo === undefined ? 44.39 : o.lo, o.cid ?? 'cid-aaaaaaaa',
   o.nm ?? 'سعد', o.ph ?? '07701112222', o.ph2 ?? ''])).rows[0].id);
const refused = async (m, f) => { await assert.rejects(f(), m); n++; };
const orders = async () => (await db.query('select id, data from public.dlv_orders order by id')).rows;

// total is computed from provider prices (the client sends only index + quantity)
const oid = await order(U, C, [{ i: 0, q: 2 }, { i: 2, q: 1 }], { cid: 'cid-total-01' });
let o = (await orders()).find(r => r.id === oid).data;
eq([o.u, o.pv, o.k, o.st, o.sub, o.fee, o.tot, o.ar], [U, C, 'water', 'new', 3500, 500, 4000, 'القلعة'], 'order totals come from provider prices');
eq(o.it, [{ n: 'جالون 20 لتر', p: 1500, q: 2 }, { n: 'قنينة', p: 500, q: 1 }], 'order lines carry provider names and prices');

// quantities and items are validated
for (const [m, items] of [['q=0', [{ i: 0, q: 0 }]], ['q=21', [{ i: 0, q: 21 }]], ['no items', []], ['index out of range', [{ i: 9, q: 1 }]],
    ['negative index', [{ i: -1, q: 1 }]], ['kind not offered by provider', [{ i: 1, q: 1 }]], ['not an array', { i: 0, q: 1 }]]) {
  await refused(m, () => order(U, C, items, { cid: 'cid-bad-' + m.length + m[0] }));
}

// provider must be approved, open, cover the area, and not be the caller
await ins(V, V, P());
await refused('unapproved provider', () => order(U, V, [{ i: 0, q: 1 }], { cid: 'cid-unappr-1' }));
await staffSet(V, { ok: 1, pd: 0 });
await refused('provider closed (on=0)', () => order(U, V, [{ i: 0, q: 1 }], { cid: 'cid-closed-01' }));
await refused('area not covered', () => order(U, C, [{ i: 0, q: 1 }], { area: 'الحويجة', cid: 'cid-area-001' }));
await refused('self order', () => order(C, C, [{ i: 0, q: 1 }], { cid: 'cid-self-0001' }));
await refused('unknown provider', () => order(U, '07700000099', [{ i: 0, q: 1 }], { cid: 'cid-noprov-01' }));
await refused('bad client token', () => order(U, C, [{ i: 0, q: 1 }], { cid: 'x' }));

// double submit: the same client token returns the same order
const again = await order(U, C, [{ i: 0, q: 2 }, { i: 2, q: 1 }], { cid: 'cid-total-01' });
eq(again, oid, 'same cid returns the same order id');
eq((await orders()).length, 1, 'only one order row exists after all the refusals and the repeat');

// the provider is notified; the customer is not
const nt = (await db.query("select data from public.notifs where data->>'k' = 'dlo'")).rows.map(r => r.data);
eq(nt.length, 1, 'one dlo notification');
eq([nt[0].to, nt[0].pid], [C, oid], 'dlo goes to the provider and names the order');

// reads: customer and provider see it, a stranger does not; nobody writes directly
eq((await as('authenticated', U, () => db.query('select id from public.dlv_orders'))).rows.length, 1, 'customer reads own order');
eq((await as('authenticated', C, () => db.query('select id from public.dlv_orders'))).rows.length, 1, 'provider reads own order');
eq((await as('authenticated', V, () => db.query('select id from public.dlv_orders'))).rows.length, 0, 'stranger sees nothing');
await as('authenticated', U, async () => {
  await assert.rejects(db.query("insert into public.dlv_orders(id, data) values ('hack', '{}')"), /permission denied|row-level security/);
  await assert.rejects(db.query("update public.dlv_orders set data = data || '{\"tot\":1}'"), /permission denied|row-level security/);
}); n += 2;
await as('anon', '', async () => { await assert.rejects(db.query("select public.dlv_order('x','[]','a','',null,null,'cid-anon-0001')"), /permission denied/); }); n++;

// ---- status, cancel, rating ----
const call = (phone, fn, ...args) => as('authenticated', phone, async () => { const ph = args.map((_, i) => '$' + (i + 1)).join(','); await db.query(`select public.${fn}(${ph})`, args); });
const st = async id => (await orders()).find(r => r.id === id).data;
const dls = async () => (await db.query("select data from public.notifs where data->>'k' = 'dls' order by (data->>'ts')::bigint, id")).rows.map(r => r.data);
const mk = (cid, q = 1) => order(U, C, [{ i: 0, q }], { cid });

// who may change a status, and which jumps are allowed
await refused('stranger provider changes order', () => call(V, 'dlv_status', oid, 'acc'));
await refused('customer cannot change status', () => call(U, 'dlv_status', oid, 'acc'));
await refused('new to done skips steps', () => call(C, 'dlv_status', oid, 'done'));
await refused('new to way skips steps', () => call(C, 'dlv_status', oid, 'way'));
await refused('unknown status', () => call(C, 'dlv_status', oid, 'zzz'));
await refused('unknown order', () => call(C, 'dlv_status', 'no-such-order', 'acc'));
eq((await st(oid)).st, 'new', 'refused changes leave the order untouched');
eq((await dls()).length, 0, 'no dls notification yet');
await call(C, 'dlv_status', oid, 'acc');
eq((await st(oid)).st, 'acc', 'new to acc');
let ns = await dls();
eq([ns.length, ns[0].to, ns[0].pid, ns[0].t], [1, U, oid, 'acc'], 'dls goes to the customer with the new status');
await refused('acc to done skips way', () => call(C, 'dlv_status', oid, 'done'));
await call(C, 'dlv_status', oid, 'way');
await call(C, 'dlv_status', oid, 'done');
eq((await st(oid)).st, 'done', 'way to done');
await refused('done to acc goes backwards', () => call(C, 'dlv_status', oid, 'acc'));
await refused('done to rej', () => call(C, 'dlv_status', oid, 'rej'));
eq((await row(C)).jobs, 1, 'provider jobs counter counts the delivered order');

// reject paths and cancel rules
const o2 = await mk('cid-rej-0001'); await call(C, 'dlv_status', o2, 'rej'); eq((await st(o2)).st, 'rej', 'new to rej');
const o3 = await mk('cid-rej-0002'); await call(C, 'dlv_status', o3, 'acc'); await call(C, 'dlv_status', o3, 'rej'); eq((await st(o3)).st, 'rej', 'acc to rej');
const o4 = await mk('cid-rej-0003'); await call(C, 'dlv_status', o4, 'acc'); await call(C, 'dlv_status', o4, 'way');
await refused('way to rej', () => call(C, 'dlv_status', o4, 'rej'));
const o5 = await mk('cid-can-0001'); await call(U, 'dlv_cancel', o5); eq((await st(o5)).st, 'cx', 'customer cancels new');
ns = await dls(); eq(ns[ns.length - 1].to, C, 'cancel notifies the provider');
const o6 = await mk('cid-can-0002'); await call(C, 'dlv_status', o6, 'acc'); await call(U, 'dlv_cancel', o6); eq((await st(o6)).st, 'cx', 'customer cancels acc');
await refused('cancel on the way', () => call(U, 'dlv_cancel', o4));
await refused('cancel when done', () => call(U, 'dlv_cancel', oid));
await refused('cancel an already cancelled order', () => call(U, 'dlv_cancel', o5));
const o7 = await mk('cid-can-0003');
await refused('provider cannot cancel as customer', () => call(C, 'dlv_cancel', o7));
await refused('stranger cannot cancel', () => call(V, 'dlv_cancel', o4));
await refused('cancelled order cannot move', () => call(C, 'dlv_status', o5, 'acc'));

// rating: customer only, after done, once, 1..5, and it feeds the provider's rating
await refused('rate before done', () => call(U, 'dlv_rate', o4, 5, ''));
for (const bad of [0, 6, -1]) await refused('stars ' + bad, () => call(U, 'dlv_rate', oid, bad, ''));
await refused('provider cannot rate own order', () => call(C, 'dlv_rate', oid, 5, ''));
await refused('stranger cannot rate', () => call(V, 'dlv_rate', oid, 5, ''));
await call(U, 'dlv_rate', oid, 4, 'ممتاز'.repeat(100));
let r = await st(oid);
eq([r.rt, r.rn.length <= 200], [4, true], 'rating stored on the order with a capped note');
eq((await row(C)).rt, { n: 1, s: 4 }, 'provider rating updated');
await refused('rate twice', () => call(U, 'dlv_rate', oid, 1, ''));
eq((await row(C)).rt, { n: 1, s: 4 }, 'second rating changed nothing');
await call(C, 'dlv_status', o4, 'done'); await call(U, 'dlv_rate', o4, 5);
eq([(await row(C)).rt, (await row(C)).jobs], [{ n: 2, s: 9 }, 2], 'two ratings add up');
await as('authenticated', U, async () => { await assert.rejects(db.query("update public.dlv_orders set data = data || '{\"st\":\"done\"}'"), /permission denied|row-level security/); }); n++;
await as('anon', '', async () => { await assert.rejects(db.query("select public.dlv_status('x','acc')"), /permission denied/); await assert.rejects(db.query("select public.dlv_cancel('x')"), /permission denied/); await assert.rejects(db.query("select public.dlv_rate('x',5,'')"), /permission denied/); }); n += 3;


// ---- grocery (groc): products with photos or icons, bigger carts, edits without review ----
const G = '07788880001', GURL = 'https://media.ejari.site/07788880001/1-a.webp';
const gp = (i, o = {}) => ({ k: 'groc', n: 'منتج ' + i, p: 1000 + i, u: 'حبة', img: '', ic: 'other', off: 0, ...o });
await ins(G, G, P({ ks: ['groc', 'x'], pr: [
  gp(0, { img: GURL, ic: 'bread', off: true }), gp(1, { img: 'javascript:alert(1)', ic: 'hack' }), gp(2, { img: 'https://evil.example.com/a.png' }),
  gp(3, { img: 'https://ekwbasxspwqynfelyhkr.supabase.co/storage/v1/object/public/media/u/a.webp' }), ...Array.from({ length: 70 }, (_, i) => gp(i + 4))] }));
d = await row(G);
eq(d.ks, ['groc'], 'groc is an allowed kind and unknown kinds are dropped');
eq(d.pr.length, 60, 'a grocery store may list 60 products');
eq([d.pr[0].img, d.pr[0].ic, d.pr[0].off], [GURL, 'bread', 1], 'photo, icon and sold-out flag are kept');
eq([d.pr[1].img, d.pr[1].ic, d.pr[2].img], ['', '', ''], 'photos from other hosts or schemes and unknown icons are dropped');
ok(d.pr[3].img.startsWith('https://ekwbasxspwqynfelyhkr.supabase.co/storage/v1/object/public/media/'), 'photos from the project storage are allowed');
ok(d.pr.every(x => x.k === 'groc' && x.p >= 0), 'grocery products keep their kind');
await staffSet(G, { ok: 1, pd: 0 });
await upd(G, G, { ...(await row(G)), on: 1, pr: (await row(G)).pr.map((x, i) => i === 5 ? { ...x, p: 4321 } : x) });
d = await row(G);
eq([d.ok, d.on, d.pr[5].p], [1, 1, 4321], 'changing a price or adding products keeps the store approved');
await upd(G, G, { ...d, n: 'اسم ثاني' });
eq((await row(G)).ok, 0, 'changing the store name still sends it back to review');
await staffSet(G, { ok: 1, pd: 0, on: 1 });
// carts
const many = k => Array.from({ length: k }, (_, i) => ({ i: i + 4, q: 1 }));
const og = await order(U, G, many(25), { cid: 'cid-groc-25a' });
eq((await orders()).find(r => r.id === og).data.it.length, 25, 'a grocery order may hold 25 lines');
await refused('31 lines', () => order(U, G, many(31), { cid: 'cid-groc-31a' }));
await refused('11 water lines', () => order(U, C, Array.from({ length: 11 }, () => ({ i: 0, q: 1 })), { cid: 'cid-water-11a' }));
await refused('sold-out product', () => order(U, G, [{ i: 0, q: 1 }], { cid: 'cid-groc-off1' }));
eq((await orders()).filter(r => r.data.pv === G).length, 1, 'refused grocery orders were not stored');

// ---- kerosene (oil): seller type and today's roaming schedule ----
const O = '07788880002';
const op = (i, o = {}) => ({ k: 'oil', n: 'نفط أبيض ' + i, p: 1500 + i, u: 'لتر', ...o });
await ins(O, O, P({ ks: ['oil', 'zz'], ty: 'tm', sch: { d: '2026-12-18', hf: '09:00', ht: '14:00', ar: ['القلعة', ' ', 'عرفة', 'ح'.repeat(80)] }, pr: [op(0), op(1), { k: 'oil', n: 'بلا سعر', p: -3 }] }));
d = await row(O);
eq(d.ks, ['oil'], 'oil is an allowed kind');
eq(d.pr.map(x => x.k + x.p), ['oil1500', 'oil1501'], 'oil products are kept and bad ones dropped');
eq([d.ty, d.sch.d, d.sch.hf, d.sch.ht], ['tm', '2026-12-18', '09:00', '14:00'], 'seller type and schedule are kept');
eq(d.sch.ar.length, 3, 'schedule areas are trimmed and blanks dropped');
ok(d.sch.ar.every(a => a.length <= 40), 'schedule area names are bounded');
for (const [m, sch] of [['bad date', { d: '18/12/2026', hf: '09:00', ht: '14:00', ar: ['القلعة'] }], ['bad time', { d: '2026-12-18', hf: '25:00', ht: '14:00', ar: ['القلعة'] }], ['not an object', 'x']]) {
  await upd(O, O, { ...(await row(O)), sch });
  eq((await row(O)).sch, null, 'schedule with ' + m + ' is dropped');
}
await upd(O, O, { ...(await row(O)), ty: 'zz' });
eq((await row(O)).ty, '', 'unknown seller type becomes empty');
await staffSet(O, { ok: 1, pd: 0, ty: 'tm' });
await upd(O, O, { ...(await row(O)), on: 1, sch: { d: '2026-12-19', hf: '08:00', ht: '12:00', ar: ['عرفة'] } });
d = await row(O);
eq([d.ok, d.sch.d], [1, '2026-12-19'], 'changing today\'s schedule keeps the approval');
await upd(O, O, { ...d, ty: 'ps' });
eq([(await row(O)).ok, (await row(O)).pd], [0, 1], 'changing the seller type sends it back to review');
await staffSet(O, { ok: 1, pd: 0, on: 1 });
const oo = await order(U, O, [{ i: 0, q: 2 }], { cid: 'cid-oil-0001' });
eq([(await orders()).find(r => r.id === oo).data.k, (await orders()).find(r => r.id === oo).data.tot], ['oil', 3000 + 500], 'an oil order is priced by the server');

// ---- customer contact on water/gas/oil orders ----
const oc = (await orders()).find(r => r.id === oo).data;
eq([oc.cn, oc.cp, oc.cp2, oc.gps, oc.la, oc.lo], ['سعد', '07701112222', '', 1, 35.46, 44.39], 'order stores the customer name, phone and exact location');
const o2x = await order(U, O, [{ i: 0, q: 1 }], { cid: 'cid-oil-0002', ph2: '07709998888' });
eq((await orders()).find(r => r.id === o2x).data.cp2, '07709998888', 'second phone is kept when valid');
await refused('no name', () => order(U, O, [{ i: 0, q: 1 }], { cid: 'cid-nn-00001', nm: ' ' }));
await refused('short name', () => order(U, O, [{ i: 0, q: 1 }], { cid: 'cid-nn-00002', nm: 'س' }));
await refused('bad phone', () => order(U, O, [{ i: 0, q: 1 }], { cid: 'cid-ph-00001', ph: '0770' }));
await refused('empty phone', () => order(U, O, [{ i: 0, q: 1 }], { cid: 'cid-ph-00002', ph: '' }));
await refused('bad second phone', () => order(U, O, [{ i: 0, q: 1 }], { cid: 'cid-ph-00003', ph2: '12345' }));
await refused('no location', () => order(U, O, [{ i: 0, q: 1 }], { cid: 'cid-lo-00001', la: null, lo: null }));
await refused('location outside Iraq', () => order(U, O, [{ i: 0, q: 1 }], { cid: 'cid-lo-00002', la: 51.5, lo: -0.12 }));
const og2 = await order(U, G, [{ i: 1, q: 1 }], { cid: 'cid-groc-nc01', nm: '', ph: '', la: null, lo: null });
eq([(await orders()).find(r => r.id === og2).data.cn, (await orders()).find(r => r.id === og2).data.gps], ['', 0], 'grocery orders still need no contact details or exact location');
eq((await db.query("select count(*)::int c from pg_proc where proname = 'dlv_order'")).rows[0].c, 1, 'only the new dlv_order exists');

await db.close();
console.log(`${n}/${n}`);
