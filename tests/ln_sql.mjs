// Optional offline integration test for the lines board tables and RPCs. Install @electric-sql/pglite in a scratch
// directory and run: NODE_PATH=<scratch>/node_modules node tests/ln_sql.mjs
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
await db.exec(sql('20270105_lines.sql'));
await db.exec(sql('20270110_lines_v2.sql'));

async function as(role, phone, fn, staff = false) {
  await db.query("select set_config('test.phone', $1, false), set_config('test.staff', $2, false)", [phone || '', staff ? '1' : '']);
  await db.exec('set role ' + role);
  try { return await fn(); } finally { await db.exec('reset role'); }
}
const call = (phone, fn, args = [], staff = false, role = 'authenticated') =>
  as(role, phone, () => db.query(`select public.${fn}(${args.map((_, i) => '$' + (i + 1)).join(',')}) r`, args), staff);
const PAY = o => JSON.stringify({ ph: '07700000001', la: 35.4, lo: 44.3, ...o });
const err = async (...a) => { try { await call(...a); return null; } catch (e) { return String(e.message); } };
const save = (phone, p) => call(phone, 'ln_save', [JSON.stringify({ ph: phone, la: 35.46, lo: 44.39, ...p })]);
const pub = async id => (await db.query('select data from public.ln_posts where id = $1', [id])).rows[0]?.data;
const priv = async id => (await db.query('select u, ph from public.ln_priv where id = $1', [id])).rows[0];
const setPost = (id, patch) => db.query("update public.ln_posts set data = data || $2::jsonb where id = $1", [id, JSON.stringify(patch)]);
const D = (o = {}) => ({ id: 'l_drv1', k: 'd', fa: 'الرشاد', to: 'شركة نفط الشمال', hf: '07:00', ht: '15:00', dy: [0, 1, 2, 3, 4], st: 3, pr: 50000, ...o });
const S = (o = {}) => ({ id: 'l_sek1', k: 's', fa: 'القلعة', to: 'مديرية التربية', hf: '07:30', ht: '', dy: [0, 1, 2, 3, 4], sh: 0, ...o });
const A = '07711111111', B = '07722222222', C = '07733333333', ST = '07700000000';
const approve = id => setPost(id, { ok: 1, pd: 0 });

// save: server owns approval, expiry and the driver's phone
await save(A, D({ ok: 0, pd: 1, ex: 1, ts: 1, rj: 1 }));
let d = await pub('l_drv1');
eq([d.ok, d.pd, d.rj, d.ph, d.k, d.st, d.pr], [1, 0, 0, A, 'd', 3, 50000], 'a new post goes live at once and the client cannot set server fields');
ok(d.ex > Date.now() + 29 * 864e5 && d.ex < Date.now() + 31 * 864e5, 'expiry is about 30 days ahead');
eq(await priv('l_drv1'), { u: A, ph: A }, 'owner and the phone typed in the form are stored privately');
eq([d.la, d.lo], [35.46, 44.39], 'the pickup point is stored on the public post');
eq((await save(A, D())).rows[0].r, 'l_drv1', 'save returns the id');

// seeker with hidden phone: public row never carries it, owner gets it through ln_mine
await save(B, S());
d = await pub('l_sek1');
eq([d.ph, d.sh, d.st, d.pr], ['', 0, 0, 0], 'seeker public row has no phone');
ok(!JSON.stringify(d).includes(B), 'seeker phone is nowhere in the public row');
eq((await priv('l_sek1')).ph, B, 'seeker phone is private');
const mine = (await call(B, 'ln_mine')).rows.map(r => r.r);
eq([mine.length, mine[0].ph, mine[0].id], [1, B, 'l_sek1'], 'ln_mine returns own post with the phone');
eq((await call(A, 'ln_mine')).rows.map(r => r.r.id), ['l_drv1'], 'ln_mine returns only own posts');

// ownership, idempotency, limit
ok(/forbidden/.test(await err(C, 'ln_save', [PAY(D())])), 'another user cannot overwrite a post id');
await save(A, D()); await save(A, D());
eq((await db.query("select count(*)::int c from public.ln_posts where id = 'l_drv1'")).rows[0].c, 1, 'same id twice is one post');
await save(A, D({ id: 'l_drv2' })); await save(A, D({ id: 'l_drv3' }));
ok(/limit/.test(await err(A, 'ln_save', [PAY(D({ id: 'l_drv4' }))])), 'fourth post is rejected');
ok(/bad_id/.test(await err(C, 'ln_save', [PAY(D({ id: 'x1' }))])), 'bad id is rejected');
ok(/login/.test(await err('', 'ln_save', [PAY(D({ id: 'l_zzz9' }))])), 'visitor cannot save');

// validation
for (const [bad, why] of [[{ st: 0 }, 'seats 0'], [{ st: 9 }, 'seats 9'], [{ dy: [0, 7] }, 'day 7'], [{ dy: [] }, 'no days'], [{ hf: '25:00' }, 'hour 25'], [{ to: '  ' }, 'empty destination'], [{ fa: '' }, 'empty origin'], [{ pr: 2000000 }, 'price too high'], [{ k: 'x' }, 'bad kind'], [{ ht: '9:00' }, 'bad return time']]) {
  ok(await err(C, 'ln_save', [PAY(D({ id: 'l_vv1x', ...bad }))]), 'rejects ' + why);
}
eq(await pub('l_vv1x'), undefined, 'rejected posts are not stored');
await save(C, D({ id: 'l_cc01', dy: [4, 0, 4, 2], ht: '' }));
eq((await pub('l_cc01')).dy, [0, 2, 4], 'days are deduplicated and sorted');

// review state: changing the route returns an approved post to review, changing visibility does not
await approve('l_sek1');
await save(B, S({ sh: 1 }));
d = await pub('l_sek1');
eq([d.ok, d.sh], [1, 1], 'changing sh keeps the post live');
await save(B, S({ sh: 1, to: 'مكان ثاني' }));
d = await pub('l_sek1');
eq([d.ok, d.pd, d.to], [1, 0, 'مكان ثاني'], 'editing the route keeps the post live (no review)');
await save(B, S({ sh: 1, to: 'مكان ثاني', hf: '08:00' }));
eq((await pub('l_sek1')).ok, 1, 'editing the time keeps the post live');
ok(/forbidden|bad_kind/.test(await err(B, 'ln_save', [PAY(S({ k: 'd', st: 2 }))])), 'cannot change the kind of an existing post');

// visibility: anon sees approved, unexpired posts only
await approve('l_drv1'); await approve('l_cc01');
await setPost('l_cc01', { ex: 1 });
eq((await as('anon', '', () => db.query('select id from public.ln_posts order by id'))).rows.map(r => r.id), ['l_drv1', 'l_drv2', 'l_drv3', 'l_sek1'], 'anon sees live and unexpired posts only');
await setPost('l_drv3', { ok: 0, rj: 1 });
eq((await as('authenticated', B, () => db.query('select id from public.ln_posts order by id'))).rows.map(r => r.id), ['l_drv1', 'l_drv2', 'l_sek1'], 'rejected posts are hidden from everyone but staff');
eq((await as('authenticated', ST, () => db.query('select id from public.ln_posts order by id'), true)).rows.length, 5, 'staff sees every row');

// closed tables and no direct writes
for (const t of ['ln_priv', 'ln_req']) {
  let e = null; try { await as('authenticated', A, () => db.query(`select * from public.${t}`)); } catch (x) { e = x.message; }
  ok(/permission denied/.test(e || ''), 'authenticated cannot read ' + t);
  e = null; try { await as('anon', '', () => db.query(`select * from public.${t}`)); } catch (x) { e = x.message; }
  ok(/permission denied/.test(e || ''), 'anon cannot read ' + t);
}
for (const role of ['anon', 'authenticated']) {
  let e = null; try { await as(role, A, () => db.query("insert into public.ln_posts(id,data) values ('l_hack','{}')")); } catch (x) { e = x.message; }
  ok(/permission denied/.test(e || ''), role + ' cannot insert into ln_posts');
  e = null; try { await as(role, A, () => db.query("update public.ln_posts set data = '{}'")); } catch (x) { e = x.message; }
  ok(/permission denied/.test(e || ''), role + ' cannot update ln_posts');
}
ok((await err('', 'ln_save', [PAY(D({ id: 'l_an01' }))], false, 'anon')), 'anon cannot execute ln_save');

// renew and delete
await setPost('l_drv1', { ex: 1 });
await call(A, 'ln_renew', ['l_drv1']);
ok((await pub('l_drv1')).ex > Date.now() + 29 * 864e5, 'renew extends the expiry');
await setPost('l_drv2', { ex: 1, ok: 0, rj: 1 });
await call(A, 'ln_renew', ['l_drv2']);
eq((await pub('l_drv2')).ok, 0, 'renew does not bring back a rejected post');
ok(/forbidden/.test(await err(B, 'ln_renew', ['l_drv1'])), 'renew by another user is rejected');
ok(/forbidden/.test(await err(B, 'ln_del', ['l_drv1'])), 'delete by another user is rejected');
await call(A, 'ln_del', ['l_drv1']);
eq([await pub('l_drv1'), await priv('l_drv1')], [undefined, undefined], 'delete removes both rows');
ok(await pub('l_drv2'), 'delete leaves the other posts');

if (process.env.LN_PART2 !== '0') {
  const DRV = '07744440001', SKR = '07755550001', SKR2 = '07755550002', OTH = '07766660001';
  const review = (post, act, reason = '', phone = ST, staff = true) => call(phone, 'ln_review', [post, act, reason], staff);
  await save(DRV, D({ id: 'l_dr100' })); await save(OTH, D({ id: 'l_dr200' }));
  await save(SKR, S({ id: 'l_sk100', sh: 0 })); await save(SKR2, S({ id: 'l_sk200', sh: 1 }));
  await save(DRV, S({ id: 'l_sk300', sh: 0 })); await save(SKR2, S({ id: 'l_sk400', sh: 0 }));

  // review and admin list
  ok(/forbidden/.test(await err(OTH, 'ln_review', ['l_dr100', 'ok', ''])), 'non-staff cannot review');
  ok(/forbidden/.test(await err(OTH, 'ln_admin')), 'non-staff cannot list');
  ok(/reason/.test(await err(ST, 'ln_review', ['l_dr200', 'rj', ''], true)), 'reject needs a reason');
  ok(/bad_action/.test(await err(ST, 'ln_review', ['l_dr200', 'zap', ''], true)), 'unknown action is an error');
  await review('l_dr200', 'rj', 'رقم غير صحيح');
  eq([(await pub('l_dr200')).rj, (await pub('l_dr200')).rr, (await pub('l_dr200')).ok], [1, 'رقم غير صحيح', 0], 'reject stores the reason');
  const adm = (await call(ST, 'ln_admin', [], true)).rows.map(r => r.r);
  ok(adm.some(x => x.id === 'l_sk100' && x.ph === SKR && x.u === SKR), 'staff list includes private phone and owner');

  // asking: needs an approved driver post, an approved seeker post with a hidden phone
  await review('l_sk400', 'rj', 'مخالف');
  eq((await pub('l_dr100')).ok, 1, 'posts are live without any review');
  await review('l_dr100', 'rj', 'مؤقت'); await review('l_dr100', 'ok');
  eq([(await pub('l_dr100')).ok, (await pub('l_dr100')).rj], [1, 0], 'staff can reject and reinstate a post');
  ok(/not_driver/.test(await err(OTH, 'ln_ask', ['l_sk100'])), 'a driver whose post was rejected cannot ask');
  ok(/not_driver/.test(await err(SKR2, 'ln_ask', ['l_sk100'])), 'a non-driver cannot ask');
  ok(/shown/.test(await err(DRV, 'ln_ask', ['l_sk200'])), 'cannot ask for a phone that is already shown');
  ok(/not_found/.test(await err(DRV, 'ln_ask', ['l_dr100'])), 'cannot ask on a driver post');
  ok(/not_found/.test(await err(DRV, 'ln_ask', ['l_sk400'])), 'cannot ask on a rejected post');
  ok(/own_post/.test(await err(DRV, 'ln_ask', ['l_sk300'])), 'cannot ask on own post');
  ok(/login/.test(await err('', 'ln_ask', ['l_sk100'])), 'visitor cannot ask');

  // phone is denied before approval
  ok(/denied/.test(await err(DRV, 'ln_phone', ['l_sk100'])), 'hidden phone is denied before any request');
  const rid = (await call(DRV, 'ln_ask', ['l_sk100'])).rows[0].r;
  ok(/^q_/.test(rid), 'ask returns a request id');
  eq((await call(DRV, 'ln_ask', ['l_sk100'])).rows[0].r, rid, 'asking twice returns the same request');
  let nt = (await db.query("select data from public.notifs where data->>'k' = 'lnq'")).rows.map(r => r.data);
  eq([nt.length, nt[0].to, nt[0].pid], [1, SKR, rid], 'one lnq notification goes to the seeker');
  ok(/denied/.test(await err(DRV, 'ln_phone', ['l_sk100'])), 'phone still denied while waiting');
  ok(/denied/.test(await err(OTH, 'ln_phone', ['l_sk100'])), 'other users are denied');

  // inbox never carries a seeker phone
  const inb = (await call(SKR, 'ln_inbox')).rows.map(r => r.r);
  eq([inb.length, inb[0].role, inb[0].st, inb[0].d.id], [1, 'in', 'w', 'l_dr100'], 'seeker sees the incoming request with the driver post');
  ok(!JSON.stringify(inb).includes(SKR), 'incoming inbox has no seeker phone');
  const outb = (await call(DRV, 'ln_inbox')).rows.map(r => r.r);
  eq([outb.length, outb[0].role, outb[0].d.id], [1, 'out', 'l_sk100'], 'driver sees the outgoing request');
  ok(!JSON.stringify(outb).includes(SKR), 'outgoing inbox has no seeker phone');

  // answering
  ok(/forbidden/.test(await err(OTH, 'ln_answer', [rid, true])), 'only the post owner can answer');
  ok(/not_found/.test(await err(SKR, 'ln_answer', ['q_nope', true])), 'unknown request');
  await call(SKR, 'ln_answer', [rid, true]);
  nt = (await db.query("select data from public.notifs where data->>'k' = 'lna'")).rows.map(r => r.data);
  eq([nt.length, nt[0].to, nt[0].t], [1, DRV, 'y'], 'driver is told the answer');
  ok(/closed/.test(await err(SKR, 'ln_answer', [rid, false])), 'a closed request cannot be answered again');
  eq((await call(DRV, 'ln_phone', ['l_sk100'])).rows[0].r, SKR, 'the approved driver gets the seeker phone');
  ok(/denied/.test(await err(OTH, 'ln_phone', ['l_sk100'])), 'other users still denied after approval');
  ok(/denied/.test(await err('', 'ln_phone', ['l_sk100'])), 'visitor denied');

  // visible phones
  eq((await call(OTH, 'ln_phone', ['l_sk200'])).rows[0].r, SKR2, 'a shown seeker phone is available to signed-in users');
  eq((await call(OTH, 'ln_phone', ['l_dr100'])).rows[0].r, DRV, 'a driver phone is available to signed-in users');
  eq((await call(SKR, 'ln_phone', ['l_sk100'])).rows[0].r, SKR, 'owner reads own phone');
  await setPost('l_sk200', { ex: 1 });
  ok(/denied/.test(await err(OTH, 'ln_phone', ['l_sk200'])), 'expired post denies others');
  eq((await call(SKR2, 'ln_phone', ['l_sk200'])).rows[0].r, SKR2, 'owner still reads an expired post phone');
  await setPost('l_dr100', { ok: 0 });
  ok(/denied/.test(await err(OTH, 'ln_phone', ['l_dr100'])), 'unapproved driver post denies others');
  await setPost('l_dr100', { ok: 1 });

  // declined request keeps the phone hidden; rate limit
  await save(SKR2, S({ id: 'l_sk500', sh: 0 })); await review('l_sk500', 'ok');
  const rid2 = (await call(DRV, 'ln_ask', ['l_sk500'])).rows[0].r;
  await call(SKR2, 'ln_answer', [rid2, false]);
  ok(/denied/.test(await err(DRV, 'ln_phone', ['l_sk500'])), 'declined request does not reveal the phone');
  await review('l_sk400', 'ok');
  for (let i = 0; i < 8; i++) await db.query("insert into public.ln_req(id,post,rq,dpost,ts) values ($1,$2,$3,'l_dr100',$4)", ['q_fake' + i, 'l_fake' + i, DRV, Date.now()]);
  ok(/rate/.test(await err(DRV, 'ln_ask', ['l_sk400'])), 'more than 10 requests in 24 hours is rejected');
  ok(!(await err(OTH, 'ln_inbox')), 'inbox works for any signed-in user');
  // v2: the contact number is typed in the form, the pickup point is required
  const CAP = '07744449999', MYPH = '07911112222';
  await save(CAP, D({ id: 'l_ph_own', ph: MYPH }));
  d = await pub('l_ph_own');
  eq([d.ph, (await priv('l_ph_own')).ph, (await priv('l_ph_own')).u], [MYPH, MYPH, CAP], 'a captain publishes the typed number, not the account number');
  ok(!JSON.stringify(d).includes(CAP), 'the account number is not in the public post');
  await save(CAP, S({ id: 'l_ph_sk', ph: MYPH, sh: 1 }));
  eq((await call(OTH, 'ln_phone', ['l_ph_sk'])).rows[0].r, MYPH, 'a seeker with a shown number reveals the typed number');
  for (const [bad, why] of [[{ ph: '123' }, 'short phone'], [{ ph: '' }, 'empty phone'], [{ la: null, lo: null }, 'no location'], [{ la: 51, lo: 44 }, 'location outside Iraq'], [{ la: 'x', lo: 'y' }, 'text location']]) {
    ok(await err(CAP, 'ln_save', [JSON.stringify({ ...D({ id: 'l_bad_v2' }), ph: MYPH, la: 35.4, lo: 44.3, ...bad })]), 'rejects ' + why);
  }
  eq(await pub('l_bad_v2'), undefined, 'bad posts are not stored');
  await review('l_ph_own', 'rj', 'مخالف');
  await save(CAP, D({ id: 'l_ph_own', ph: MYPH, to: 'مكان آخر' }));
  eq((await pub('l_ph_own')).ok, 0, 'editing a rejected post does not bring it back');
  await save(CAP, D({ id: 'l_ph_own', ph: '07933334444' }));
  eq([(await priv('l_ph_own')).ph, (await pub('l_ph_own')).ph], ['07933334444', '07933334444'], 'editing updates the contact number');
  for (const f of ['ln_review', 'ln_admin', 'ln_ask', 'ln_answer', 'ln_phone', 'ln_inbox']) {
    ok(!(await db.query(`select has_function_privilege('anon', p.oid, 'execute') x from pg_proc p where proname = '${f}'`)).rows[0].x, 'anon cannot execute ' + f);
  }
}
console.log(n + ' assertions passed');
