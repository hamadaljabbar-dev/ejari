import assert from 'node:assert/strict';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';
import { readFileSync } from 'node:fs';

let handler, offline = false;
const sent = [], full = [];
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
    subscribe: ({ endpoint }) => ({ pushTextMessage: async msg => { const m = JSON.parse(msg); sent.push([endpoint, m.url]); full.push(m); } })
  }) }
};
const code = readFileSync(new URL('../server/push/index.ts', import.meta.url), 'utf8');
runInNewContext(stripTypeScriptTypes(code.replace(/^import .*$/gm, '')), {
  Response, webpush, createClient: () => db,
  Deno: { env: { get: () => '' }, serve: fn => { handler = fn; } }
});
const call = (k, hook = 'local', extra = {}) => handler(new Request('https://example.invalid', {
  method: 'POST', headers: { 'x-hook': hook }, body: JSON.stringify({ k, to: 'recipient', ...extra })
}));
assert.equal((await call('svo', '')).status, 403);
assert.equal((await call('svo')).status, 200);
assert.equal((await call('svm')).status, 200);
assert.deepEqual(sent, [['tech/', 'tech/?a=offers'], ['user', '?a=inbox']]);
// delivery: a new order goes to the provider, status changes to the customer; main app only, never the technicians app
sent.length = 0; full.length = 0;
assert.equal((await call('dlo', 'local', { t: '4000', pid: 'o1' })).status, 200);
assert.deepEqual(sent, [['user', '?a=dlvp']]);
assert.match(full[0].title, /توصيل/); assert.match(full[0].body, /4,000|4000/);
sent.length = 0; full.length = 0;
for (const [t, re] of [['acc', /قبل/], ['way', /بالطريق/], ['done', /وصل/], ['rej', /اعتذر/], ['cx', /ألغ/]]) {
  assert.equal((await call('dls', 'local', { t, pid: 'o1' })).status, 200);
  assert.match(full.at(-1).body, re, 'dls body for ' + t);
}
assert.ok(full.every(m => /توصيل/.test(m.title) && m.url === '?a=dlv'));
// 24-hour map: the owner hears that their place was hidden after reports; main app only
sent.length = 0; full.length = 0;
assert.equal((await call('m24h', 'local', { pid: 'm_abc' })).status, 200);
assert.deepEqual(sent, [['user', '?a=m24r']]);
assert.match(full[0].title, /مكانك/); assert.match(full[0].body, /مسكّر|مراجعة/);
// commute lines: a phone request goes to the seeker, the answer goes to the driver; main app only
sent.length = 0; full.length = 0;
assert.equal((await call('lnq', 'local', { pid: 'q_abc' })).status, 200);
assert.deepEqual(sent, [['user', '?a=lnm']]);
assert.match(full[0].title, /طلب رقم/); assert.match(full[0].body, /وافق|ارفض/);
for (const [t, re] of [['y', /وافق/], ['n', /اعتذر/]]) {
  assert.equal((await call('lna', 'local', { t, pid: 'q_abc' })).status, 200);
  assert.match(full.at(-1).body, re, 'lna body for ' + t);
}
assert.ok(full.slice(1).every(m => m.url === '?a=ln'));
offline = true;
assert.equal((await call('svm')).status, 500);
console.log('5/5 + delivery + m24 + lines');
