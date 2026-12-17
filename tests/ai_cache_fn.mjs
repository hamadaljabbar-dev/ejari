// No remote calls. The AI function answers a repeated listing description from its cache, gives every Anthropic call a timeout,
// retries once on a server error or network failure, and never lets a broken cache take the endpoint down.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

let handler, role = 'user', cacheBroken = false;
const usage = new Map(), cache = new Map();
const db = {
  auth: { getUser: async () => ({ data: { user: { id: 'mock' } } }) },
  from(table) {
    const f = {};
    let patch;
    const q = {
      select() { return q; },
      eq(k, v) { f[k] = v; return q; },
      update(v) { patch = v; return q; },
      insert(v) { if (table === 'ai_usage') usage.set(v.id, v.n); return Promise.resolve({ error: null }); },
      upsert(v) { if (cacheBroken) throw new Error('cache down'); cache.set(v.k, v.v); return Promise.resolve({ error: null }); },
      async maybeSingle() {
        if (table === 'profiles') return { data: { data: { role } } };
        if (table === 'ai_cache') { if (cacheBroken) return { error: new Error('cache down') }; return { data: cache.has(f.k) ? { v: cache.get(f.k) } : null }; }
        if (patch) { if (usage.get(f.id) !== f.n) return { data: null }; usage.set(f.id, patch.n); return { data: { id: f.id } }; }
        return { data: usage.has(f.id) ? { n: usage.get(f.id) } : null };
      }
    };
    return q;
  }
};
let calls = 0, script = [], seenSignal = false;
const src = readFileSync(new URL('../server/ai/index.ts', import.meta.url), 'utf8');
runInNewContext(stripTypeScriptTypes(src.replace(/^import .*$/gm, '')), {
  Response, createClient: () => db, crypto, TextEncoder, AbortSignal, setTimeout: (fn) => fn(), console: { error() {} },
  Deno: { env: { get: () => 'mock' }, serve: fn => { handler = fn; } },
  fetch: async (_u, o) => {
    calls++; seenSignal = !!(o && o.signal);
    const step = script.length ? script.shift() : 'ok';
    if (step === 'throw') throw new Error('network');
    if (typeof step === 'number') return new Response('{}', { status: step });
    return Response.json({ content: [{ text: 'وصف ' + calls }] });
  }
});
const call = async (action, f = { t: 'شقة', gov: 'كركوك', city: 'القلعة', price: '500000' }) => {
  const r = await handler(new Request('https://example.invalid', { method: 'POST', body: JSON.stringify({ action, f }) }));
  return { status: r.status, body: await r.json() };
};
const used = () => [...usage.values()].reduce((a, b) => a + b, 0);

let r = await call('desc');
assert.equal(r.status, 200); assert.equal(calls, 1); assert.equal(cache.size, 1, 'answer is cached');
assert.ok(seenSignal, 'every Anthropic call carries a timeout signal');
const first = r.body.text, usedAfterFirst = used();
r = await call('desc', { t: ' شقة ', gov: 'كركوك', city: 'القلعة', price: '500000' });
assert.equal(r.body.text, first, 'same question (spacing aside) returns the cached text'); assert.equal(calls, 1, 'no second Anthropic call');
assert.equal(used(), usedAfterFirst, 'a cache hit does not use the daily allowance');
r = await call('desc', { t: 'شقة', gov: 'كركوك', city: 'عرفة', price: '500000' });
assert.equal(calls, 2, 'different facts are a new question'); assert.notEqual(r.body.text, first);
cacheBroken = true;
r = await call('desc', { t: 'دار', gov: 'كركوك' });
assert.equal(r.status, 200, 'a broken cache never breaks the endpoint'); assert.equal(calls, 3);
cacheBroken = false;
script = [503]; calls = 0;
r = await call('desc', { t: 'محل', gov: 'كركوك' });
assert.equal(r.status, 200); assert.equal(calls, 2, 'one retry after a 503');
script = ['throw']; calls = 0;
r = await call('desc', { t: 'أرض', gov: 'كركوك' });
assert.equal(r.status, 200); assert.equal(calls, 2, 'one retry after a network failure');
script = ['throw', 'throw']; calls = 0;
r = await call('desc', { t: 'مخزن', gov: 'كركوك' });
assert.equal(r.status, 502); assert.equal(calls, 2, 'gives up after one retry');
script = [400]; calls = 0;
r = await call('desc', { t: 'مكتب', gov: 'كركوك' });
assert.equal(r.status, 502); assert.equal(calls, 1, 'a 400 is not retried');
role = 'admin'; script = []; calls = 0;
await call('review'); await call('review');
assert.equal(calls, 2, 'staff reviews are never cached');
console.log('10/10');
