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
// ---- iPhone tokens go to Apple with a valid ES256 token; dead tokens are dropped; blocked senders are silent
{
  const kp = await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const pem = '-----BEGIN PRIVATE KEY-----\n' + Buffer.from(await crypto.subtle.exportKey('pkcs8', kp.privateKey)).toString('base64').replace(/(.{64})/g, '$1\n') + '\n-----END PRIVATE KEY-----';
  const TOK = 'ab'.repeat(32), EP = 'https://api.push.apple.com/3/device/' + TOK;
  let h, blocked = null, env = { APNS_KEY: pem, APNS_KEY_ID: 'KID1234567', APNS_TEAM_ID: 'TEAM123456' }, reply = [200, ''];
  const reqs = [], dropped = [];
  const mk = (t) => ({ select() { return this; }, eq(k, v) { if (this.d) dropped.push(v); return this; }, in() { return this; }, delete() { this.d = 1; return this; },
    async single() { return { data: { v: 'local' } }; }, async maybeSingle() { return { data: t === 'blocks' ? blocked : { v: {} } }; },
    then(r) { r(this.d ? {} : { data: t === 'push_subs' ? [{ id: 'row1', phone: 'p', sub: { endpoint: EP, app: '' } }] : [] }); } });
  const start = () => runInNewContext(stripTypeScriptTypes(code.replace(/^import .*$/gm, '')), { Response, webpush, crypto, TextEncoder, Uint8Array, atob, btoa, Date, JSON, Math, String, console: { error() {} }, createClient: () => ({ from: mk }),
    fetch: async (u, i) => { reqs.push({ u, i }); return new Response(reply[1], { status: reply[0] }); }, Deno: { env: { get: (k) => env[k] || '' }, serve: (f) => { h = f; } } });
  const go = async (x = {}) => (await h(new Request('https://x.invalid', { method: 'POST', headers: { 'x-hook': 'local' }, body: JSON.stringify({ k: 'm', to: 'p', from: 'q', ...x }) }))).json();
  start();
  assert.equal((await go()).sent, 1);
  const { u, i } = reqs[0], body = JSON.parse(i.body), [a, b, c] = i.headers.authorization.replace('bearer ', '').split('.');
  assert.equal(u, EP); assert.equal(i.headers['apns-topic'], 'iq.ejari.app'); assert.equal(body.url, '?a=inbox'); assert.match(body.aps.alert.title, /رسالة/);
  assert.equal(JSON.parse(Buffer.from(b, 'base64url')).iss, 'TEAM123456');
  assert.ok(await crypto.subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, kp.publicKey, Buffer.from(c, 'base64url'), Buffer.from(a + '.' + b)), 'jwt signature');
  reply = [410, '{"reason":"Unregistered"}']; assert.equal((await go()).sent, 0); assert.ok(dropped.includes('row1'));
  dropped.length = 0; reply = [500, '']; assert.equal((await go()).sent, 0); assert.ok(!dropped.includes('row1'));
  reply = [200, '']; reqs.length = 0; blocked = { phone: 'p' }; assert.equal((await go()).sent, 0); assert.equal(reqs.length, 0);
  blocked = null; env = {}; start(); assert.equal((await go()).sent, 0); assert.equal(reqs.length, 0); assert.ok(!dropped.includes('row1'));
  console.log('apns 6/6');
}
