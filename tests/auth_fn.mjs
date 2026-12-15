// Exercise the Edge handler with in-memory Auth and PostgREST responses.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

const source = readFileSync(new URL('../server/ejari-auth/index.ts', import.meta.url), 'utf8');
let handler, failing, deletes = 0;
const result = op => ({ error: op === failing ? new Error('private detail') : null });
const profile = { id: 'test', phone: '07711111111', data: { role: 'admin' } };
const db = {
  auth: {
    getUser: async () => ({ data: { user: profile } }),
    admin: {
      updateUserById: async () => result('password'),
      deleteUser: async () => { deletes++; return result('delete'); }
    }
  },
  rpc: async name => result(name),
  from: () => ({
    select() { return this; }, eq() { return this; },
    maybeSingle: async () => ({ data: profile })
  })
};
runInNewContext(stripTypeScriptTypes(source.replace(/^import .*$/gm, '')), {
  Response, createClient: () => db,
  Deno: { env: { get: () => '' }, serve: fn => { handler = fn; } }
});
async function call(action, failure, status) {
  failing = failure;
  const r = await handler(new Request('https://example.invalid', {
    method: 'POST', headers: { Authorization: 'Bearer mock' },
    body: JSON.stringify({ action, phone: profile.phone, pw: 'test-only' })
  }));
  assert.equal(r.status, status);
  assert.equal(r.headers.get('cache-control'), 'no-store');
  if (status === 500) assert.deepEqual(await r.json(), { error: 'server' });
}
await call('reset-pw', 'password', 500);
await call('reset-pw', null, 200);
await call('delete-me', 'purge_phone', 500);
assert.equal(deletes, 0);
await call('delete-me', 'delete', 500);
await call('delete-me', null, 200);
assert.equal(deletes, 2);
console.log('5/5');
