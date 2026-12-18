// Optional offline integration test for the 24-hour map tables and RPCs. Install @electric-sql/pglite in a scratch
// directory and run: NODE_PATH=<scratch>/node_modules node tests/m24_sql.mjs
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
const { PGlite } = createRequire(import.meta.url)('@electric-sql/pglite');
const sql = f => readFileSync(new URL('../server/migrations/' + f, import.meta.url), 'utf8');
const db = new PGlite();
let n = 0;
const ok = (c, m) => { assert.ok(c, m); n++; };
const eq = (a, b, m) => { assert.deepEqual(a, b, m); n++; };

await db.exec(`create role anon; create role authenticated; create role service_role;
create function public.ji(v jsonb) returns int language sql immutable as $$ select case when v is null then 0 when jsonb_typeof(v) = 'number' then (v::text)::numeric::int when v::text in ('true','"1"') then 1 else 0 end $$;
create function public.my_phone() returns text language sql stable as $$ select nullif(current_setting('test.phone', true), '') $$;
create function public.is_staff() returns boolean language sql stable as $$ select coalesce(current_setting('test.staff', true), '') = '1' $$;
create function public.is_service() returns boolean language sql stable as $$ select coalesce(current_setting('test.service', true), '') = '1' $$;
grant usage on schema public to anon, authenticated, service_role;`);
await db.exec("create table public.notifs (id text primary key, data jsonb not null)");
await db.exec(sql('20270104_m24_places.sql'));
await db.exec(sql('20270107_m24_categories.sql'));
await db.exec(sql('20270111_m24_media.sql'));
if (process.env.M24_REPORTS !== '0') await db.exec(sql('20270104_m24_reports.sql'));

async function as(role, phone, fn, staff = false) {
  await db.query("select set_config('test.phone', $1, false), set_config('test.staff', $2, false)", [phone || '', staff ? '1' : '']);
  await db.exec('set role ' + role);
  try { return await fn(); } finally { await db.exec('reset role'); }
}
const row = async id => (await db.query('select data from public.m24_places where id = $1', [id])).rows[0]?.data;
const P = (o = {}) => ({ n: 'صيدلية الشفاء', c: 'ph', ph: '07701234567', la: 35.46, lo: 44.39, ...o });
const ins = (phone, id, d) => as('authenticated', phone, () => db.query('insert into public.m24_places(id, data) values ($1, $2)', [id, d]));
const upd = (phone, id, d) => as('authenticated', phone, () => db.query('update public.m24_places set data = $2 where id = $1', [id, d]));
const staff = (id, patch) => as('authenticated', '07700000000', () => db.query('update public.m24_places set data = data || $2::jsonb where id = $1', [id, patch]), true);
const A = '07711111111', B = '07722222222';

// owner cannot grant approval, clear reports or unhide
await ins(A, 'm_a1', P({ ok: 1, pd: 0, hd: 1, rc: 9, rj: 1, u: B }));
let d = await row('m_a1');
eq([d.ok, d.pd, d.hd, d.rc, d.rj, d.u], [0, 1, 0, 0, 0, A], 'insert forces server-owned fields and owner');
eq(d.c, 'ph', 'category kept');

// id must look like m_*
await ins(A, 'x_bad', P());
eq(await row('x_bad'), undefined, 'id without m_ prefix is rejected');

// at most 5 places per owner
for (let i = 2; i <= 5; i++) await ins(A, 'm_a' + i, P());
await ins(A, 'm_a6', P());
eq(await row('m_a6'), undefined, 'sixth place is rejected');

// clean: unknown category -> ot, out-of-range coordinates dropped, bad phone dropped
await ins(B, 'm_b1', P({ c: 'zz', la: 90, lo: 10, ph: '123' }));
d = await row('m_b1');
eq([d.c, d.la, d.lo, d.ph], ['ot', null, null, ''], 'clean normalises category, coordinates and phone');
for (const [c, want] of [['sm', 'sm'], ['rs', 'rs'], ['bk', 'bk'], ['fd', 'rs'], ['ph', 'ph'], ['xx', 'ot']]) {
  await ins(B, 'm_cat_' + c, P({ c }));
  eq((await row('m_cat_' + c)).c, want, 'category ' + c + ' becomes ' + want);
  await as('authenticated', B, () => db.query('delete from public.m24_places where id = $1', ['m_cat_' + c]));
}

// owner cannot self-approve through an update
await upd(A, 'm_a1', { ...(await row('m_a1')), ok: 1, pd: 0, hd: 0, rc: 0 });
eq((await row('m_a1')).ok, 0, 'owner update cannot approve');

// staff approval needs phone and coordinates
await staff('m_b1', { ok: 1, pd: 0 });
eq((await row('m_b1')).ok, 0, 'staff cannot approve a place without phone/coordinates');
await staff('m_a1', { ok: 1, pd: 0 });
eq([(await row('m_a1')).ok, (await row('m_a1')).pd], [1, 0], 'staff approves a complete place');

// editing name, category, phone or location sends it back to review; other edits do not exist, so check each
for (const edit of [{ n: 'اسم جديد' }, { c: 'bk' }, { ph: '07709999999' }, { la: 35.5 }, { lo: 44.5 }]) {
  await staff('m_a1', { ok: 1, pd: 0 });
  await upd(A, 'm_a1', { ...(await row('m_a1')), ...edit });
  d = await row('m_a1');
  eq([d.ok, d.pd], [0, 1], 'editing ' + Object.keys(edit)[0] + ' returns the place to review');
}

// visibility: anon sees approved and not hidden; owner sees own; hidden stays out for others
await staff('m_a1', { ok: 1, pd: 0 });
await staff('m_a2', { ok: 1, pd: 0, hd: 1 });
eq((await as('anon', '', () => db.query('select id from public.m24_places order by id'))).rows.map(r => r.id), ['m_a1'], 'anon sees approved visible only');
eq((await as('authenticated', A, () => db.query('select id from public.m24_places where data->>\'u\' = $1 order by id', [A]))).rows.length, 5, 'owner sees own including hidden/pending');
eq((await as('authenticated', B, () => db.query('select id from public.m24_places order by id'))).rows.map(r => r.id).filter(i => i.startsWith('m_a')), ['m_a1'], 'other users do not see hidden or pending');

// delete: owner own, others not
await as('authenticated', B, () => db.query("delete from public.m24_places where id = 'm_a3'"));
ok(await row('m_a3'), 'foreign delete is a no-op');
await as('authenticated', A, () => db.query("delete from public.m24_places where id = 'm_a3'"));
eq(await row('m_a3'), undefined, 'owner deletes own place');

if (process.env.M24_REPORTS !== '0') {
  const C = '07733333333', D = '07744444444', E = '07755555555';
  const rep = (phone, id) => as('authenticated', phone, () => db.query('select public.m24_report($1) r', [id]));
  const repErr = async (phone, id) => { try { await rep(phone, id); return null; } catch (e) { return String(e.message); } };
  await staff('m_a4', { ok: 1, pd: 0 });
  await staff('m_a5', { ok: 0 });

  eq((await rep(B, 'm_a1')).rows[0].r, 1, 'first report counts');
  eq((await rep(B, 'm_a1')).rows[0].r, 1, 'same reporter twice still counts once');
  ok(await repErr(A, 'm_a1'), 'owner cannot report their own place');
  ok(await repErr(null, 'm_a1'), 'a visitor cannot report');
  ok(await repErr(B, 'm_zzz'), 'unknown place is rejected');
  ok(await repErr(B, 'm_a5'), 'unapproved place is rejected');
  eq((await row('m_a1')).hd, 0, 'two reports do not hide the place yet');
  await rep(C, 'm_a1');
  eq([(await row('m_a1')).rc, (await row('m_a1')).hd], [2, 0], 'rc counts distinct reporters');
  eq((await rep(D, 'm_a1')).rows[0].r, 3, 'third distinct reporter');
  eq((await row('m_a1')).hd, 1, 'three distinct reporters hide the place');
  const nt = (await db.query("select data from public.notifs where data->>'k' = 'm24h'")).rows.map(r => r.data);
  eq([nt.length, nt[0].to, nt[0].pid], [1, A, 'm_a1'], 'owner is notified once with the place id');
  await rep(E, 'm_a1');
  eq((await db.query("select count(*)::int c from public.notifs where data->>'k' = 'm24h'")).rows[0].c, 1, 'no second notification after hiding');
  let perr = null; try { await as('authenticated', B, () => db.query('select * from public.m24_reports')); } catch (e) { perr = e.message; }
  ok(/permission denied/.test(perr || ''), 'no direct read of reports');

  const rev = (phone, id, act, st = true) => as('authenticated', phone, () => db.query('select public.m24_review($1,$2)', [id, act]), st);
  let rerr = null; try { await rev(B, 'm_a1', 'keep', false); } catch (e) { rerr = e.message; }
  ok(rerr, 'non-staff cannot review');
  await rev('07700000000', 'm_a1', 'keep');
  d = await row('m_a1');
  eq([d.hd, d.rc, d.ok], [0, 0, 1], 'keep un-hides and clears the count');
  eq((await db.query("select count(*)::int c from public.m24_reports where pid = 'm_a1'")).rows[0].c, 0, 'keep deletes the reports');
  await rep(B, 'm_a1'); await rep(C, 'm_a1'); await rep(D, 'm_a1');
  await rev('07700000000', 'm_a1', 'remove');
  d = await row('m_a1');
  eq([d.ok, d.rj, d.hd], [0, 1, 0], 'remove rejects the place');
  let berr = null; try { await rev('07700000000', 'm_a1', 'zap'); } catch (e) { berr = e.message; }
  ok(berr, 'unknown action is an error');
  ok(!(await db.query("select has_function_privilege('anon','public.m24_report(text)','execute') x")).rows[0].x, 'anon cannot execute m24_report');
  ok((await db.query("select has_function_privilege('authenticated','public.m24_report(text)','execute') x")).rows[0].x, 'authenticated can execute m24_report');
}

// ---- WhatsApp, photos and the delivery flag ----
const IM = 'https://media.ejari.site/p/', IM2 = 'https://ekwbasxspwqynfelyhkr.supabase.co/storage/v1/object/public/media/x.webp';
await ins(B, 'm_w1', P({ wa: '07709998877', dv: 1, im: [IM + 'a.webp', IM2, 'https://evil.example/x.png', 'javascript:alert(1)', IM + 'b.webp', IM + 'c.webp'] }));
d = await row('m_w1');
eq([d.wa, d.dv, d.im], ['07709998877', 1, [IM + 'a.webp', IM2, IM + 'b.webp']], 'wa and dv kept; photos limited to our hosts and to 3');
await ins(B, 'm_w2', P({ wa: '123', dv: 'yes', im: 'notalist' }));
d = await row('m_w2');
eq([d.wa, d.dv, d.im], ['', 0, []], 'bad wa, dv and im are normalised');
await ins(B, 'm_w3', P({ im: [IM + 'a.webp"onerror="x'] }));
eq((await row('m_w3')).im, [], 'a photo URL with quotes is dropped');
// editing wa or dv keeps an approved place approved; changing photos sends it back to review
await staff('m_w1', { ok: 1, pd: 0 });
await upd(B, 'm_w1', { ...(await row('m_w1')), wa: '07701110000', dv: 0 });
d = await row('m_w1');
eq([d.ok, d.pd, d.wa, d.dv], [1, 0, '07701110000', 0], 'wa and dv edits keep the place approved');
await upd(B, 'm_w1', { ...(await row('m_w1')), im: [IM + 'z.webp'] });
d = await row('m_w1');
eq([d.ok, d.pd, d.im], [0, 1, [IM + 'z.webp']], 'changing photos sends the place back to review');
// a place without photos approved before this change: editing wa does not trigger review
await ins(B, 'm_old', P());
await staff('m_old', { ok: 1, pd: 0, im: null });
await db.exec("update public.m24_places set data = data - 'im' - 'wa' - 'dv' where id = 'm_old'");
await upd(B, 'm_old', { ...(await row('m_old')), wa: '07701110000' });
d = await row('m_old');
eq([d.ok, d.wa], [1, '07701110000'], 'an older place without im stays approved when only wa is added');
console.log(n + ' assertions passed');
