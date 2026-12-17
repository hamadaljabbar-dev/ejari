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

async function as(role, phone, fn, staff = false) {
  await db.query("select set_config('test.phone', $1, false), set_config('test.staff', $2, false)", [phone || '', staff ? '1' : '']);
  await db.exec('set role ' + role);
  try { return await fn(); } finally { await db.exec('reset role'); }
}
const call = (phone, fn, args = [], staff = false, role = 'authenticated') =>
  as(role, phone, () => db.query(`select public.${fn}(${args.map((_, i) => '$' + (i + 1)).join(',')}) r`, args), staff);
const err = async (...a) => { try { await call(...a); return null; } catch (e) { return String(e.message); } };
const save = (phone, p) => call(phone, 'ln_save', [JSON.stringify(p)]);
const pub = async id => (await db.query('select data from public.ln_posts where id = $1', [id])).rows[0]?.data;
const priv = async id => (await db.query('select u, ph from public.ln_priv where id = $1', [id])).rows[0];
const setPost = (id, patch) => db.query("update public.ln_posts set data = data || $2::jsonb where id = $1", [id, JSON.stringify(patch)]);
const D = (o = {}) => ({ id: 'l_drv1', k: 'd', fa: 'الرشاد', to: 'شركة نفط الشمال', hf: '07:00', ht: '15:00', dy: [0, 1, 2, 3, 4], st: 3, pr: 50000, ph: '07700000099', ...o });
const S = (o = {}) => ({ id: 'l_sek1', k: 's', fa: 'القلعة', to: 'مديرية التربية', hf: '07:30', ht: '', dy: [0, 1, 2, 3, 4], sh: 0, ...o });
const A = '07711111111', B = '07722222222', C = '07733333333', ST = '07700000000';
const approve = id => setPost(id, { ok: 1, pd: 0 });

// save: server owns approval, expiry and the driver's phone
await save(A, D({ ok: 1, pd: 0, ex: 1, ts: 1, rj: 1 }));
let d = await pub('l_drv1');
eq([d.ok, d.pd, d.rj, d.ph, d.k, d.st, d.pr], [0, 1, 0, A, 'd', 3, 50000], 'save forces review state and uses the caller phone for drivers');
ok(d.ex > Date.now() + 29 * 864e5 && d.ex < Date.now() + 31 * 864e5, 'expiry is about 30 days ahead');
eq(await priv('l_drv1'), { u: A, ph: A }, 'owner and phone are stored privately');
eq((await call(A, 'ln_save', [JSON.stringify(D())])).rows[0].r, 'l_drv1', 'save returns the id');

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
ok(/forbidden/.test(await err(C, 'ln_save', [JSON.stringify(D())])), 'another user cannot overwrite a post id');
await save(A, D()); await save(A, D());
eq((await db.query("select count(*)::int c from public.ln_posts where id = 'l_drv1'")).rows[0].c, 1, 'same id twice is one post');
await save(A, D({ id: 'l_drv2' })); await save(A, D({ id: 'l_drv3' }));
ok(/limit/.test(await err(A, 'ln_save', [JSON.stringify(D({ id: 'l_drv4' }))])), 'fourth post is rejected');
ok(/bad_id/.test(await err(C, 'ln_save', [JSON.stringify(D({ id: 'x1' }))])), 'bad id is rejected');
ok(/login/.test(await err('', 'ln_save', [JSON.stringify(D({ id: 'l_zzz9' }))])), 'visitor cannot save');

// validation
for (const [bad, why] of [[{ st: 0 }, 'seats 0'], [{ st: 9 }, 'seats 9'], [{ dy: [0, 7] }, 'day 7'], [{ dy: [] }, 'no days'], [{ hf: '25:00' }, 'hour 25'], [{ to: '  ' }, 'empty destination'], [{ fa: '' }, 'empty origin'], [{ pr: 2000000 }, 'price too high'], [{ k: 'x' }, 'bad kind'], [{ ht: '9:00' }, 'bad return time']]) {
  ok(await err(C, 'ln_save', [JSON.stringify(D({ id: 'l_vv1x', ...bad }))]), 'rejects ' + why);
}
eq(await pub('l_vv1x'), undefined, 'rejected posts are not stored');
await save(C, D({ id: 'l_cc01', dy: [4, 0, 4, 2], ht: '' }));
eq((await pub('l_cc01')).dy, [0, 2, 4], 'days are deduplicated and sorted');

// review state: changing the route returns an approved post to review, changing visibility does not
await approve('l_sek1');
await save(B, S({ sh: 1 }));
d = await pub('l_sek1');
eq([d.ok, d.sh], [1, 1], 'changing sh keeps the approval');
await save(B, S({ sh: 1, to: 'مكان ثاني' }));
d = await pub('l_sek1');
eq([d.ok, d.pd], [0, 1], 'changing the route returns to review');
await approve('l_sek1'); await save(B, S({ sh: 1, to: 'مكان ثاني', hf: '08:00' }));
eq((await pub('l_sek1')).ok, 0, 'changing the time returns to review');
ok(/forbidden|bad_kind/.test(await err(B, 'ln_save', [JSON.stringify(S({ k: 'd', st: 2 }))])), 'cannot change the kind of an existing post');

// visibility: anon sees approved, unexpired posts only
await approve('l_drv1'); await approve('l_cc01');
await setPost('l_cc01', { ex: 1 });
eq((await as('anon', '', () => db.query('select id from public.ln_posts order by id'))).rows.map(r => r.id), ['l_drv1'], 'anon sees approved and unexpired only');
eq((await as('authenticated', B, () => db.query('select id from public.ln_posts order by id'))).rows.map(r => r.id), ['l_drv1'], 'owner does not read pending rows directly');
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
ok((await err('', 'ln_save', [JSON.stringify(D({ id: 'l_an01' }))], false, 'anon')), 'anon cannot execute ln_save');

// renew and delete
await setPost('l_drv1', { ex: 1 });
await call(A, 'ln_renew', ['l_drv1']);
ok((await pub('l_drv1')).ex > Date.now() + 29 * 864e5, 'renew extends the expiry');
await setPost('l_drv2', { ex: 1 });
await call(A, 'ln_renew', ['l_drv2']);
eq((await pub('l_drv2')).ok, 0, 'renew does not approve an unapproved post');
ok(/forbidden/.test(await err(B, 'ln_renew', ['l_drv1'])), 'renew by another user is rejected');
ok(/forbidden/.test(await err(B, 'ln_del', ['l_drv1'])), 'delete by another user is rejected');
await call(A, 'ln_del', ['l_drv1']);
eq([await pub('l_drv1'), await priv('l_drv1')], [undefined, undefined], 'delete removes both rows');
ok(await pub('l_drv2'), 'delete leaves the other posts');

if (process.env.LN_PART2 !== '0') {
  // part 2 is appended in Task 2
}
console.log(n + ' assertions passed');
