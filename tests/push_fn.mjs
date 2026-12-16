import assert from 'node:assert/strict';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';
import { readFileSync } from 'node:fs';

let handler, offline = false;
const sent = [];
const rows = ['', 'tech/'].map(app => ({ sub: { app, endpoint: app || 'user' } }));
const db = {
  from(table) {
    return {
      select() { return this; },
      eq(k, v) { this.key = v; return this; },
      single() { return { data: { v: 'local' } }; },
      maybeSingle() { return { data: { v: {} } }; },
      then(resolve) {
        assert.equal(table, 'push_subs');
        assert.equal(this.key, 'recipient');
        resolve(offline ? { error: new Error('offline') } : { data: rows });
      }
    };
  }
};
const webpush = {
  importVapidKeys: async () => ({}),
  exportApplicationServerKey: async () => 'mock',
  ApplicationServer: { new: async () => ({
    subscribe: ({ endpoint }) => ({ pushTextMessage: async msg => sent.push([endpoint, JSON.parse(msg).url]) })
  }) }
};
const code = readFileSync(new URL('../server/push/index.ts', import.meta.url), 'utf8');
runInNewContext(stripTypeScriptTypes(code.replace(/^import .*$/gm, '')), {
  Response, webpush, createClient: () => db,
  Deno: { env: { get: () => '' }, serve: fn => { handler = fn; } }
});
const call = (k, hook = 'local') => handler(new Request('https://example.invalid', {
  method: 'POST', headers: { 'x-hook': hook }, body: JSON.stringify({ k, to: 'recipient' })
}));
assert.equal((await call('svo', '')).status, 403);
assert.equal((await call('svo')).status, 200);
assert.equal((await call('svm')).status, 200);
assert.deepEqual(sent, [['tech/', 'tech/?a=offers'], ['user', '?a=inbox']]);
offline = true;
assert.equal((await call('svm')).status, 500);
console.log('5/5');
