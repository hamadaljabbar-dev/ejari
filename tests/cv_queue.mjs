// Optional offline integration test. Install @electric-sql/pglite in a scratch directory.
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
const { PGlite } = createRequire(import.meta.url)('@electric-sql/pglite');
const db = new PGlite();
await db.exec('create role anon; create role authenticated; create role service_role; create table public.job_apps(id text, data jsonb)');
await db.exec(readFileSync(new URL('../server/cv-cleanup/queue.sql', import.meta.url), 'utf8'));
const path = '11111111-1111-1111-1111-111111111111/cv.pdf';
await db.query("insert into job_apps values ('a',jsonb_build_object('cv',$1::text)),('b',jsonb_build_object('cv',$1::text)),('c','{}'),('d','{\"cv\":\"invalid\"}')", [path]);
const rows = async () => (await db.query('select path from cv_cleanup_queue')).rows;
await db.exec('begin; delete from job_apps; rollback');
assert.deepEqual(await rows(), []);
await db.exec('delete from job_apps');
assert.deepEqual(await rows(), [{ path }]);
for (const role of ['anon','authenticated']) {
  await db.exec('set role ' + role);
  await assert.rejects(rows(), /permission denied/);
  await db.exec('reset role');
}
await db.close();
console.log('4/4');
