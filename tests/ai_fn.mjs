// No remote calls. Race two requests for the final daily slot.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';

let handler, count = 14, calls = 0, unavailable = false;
const db = {
  auth: { getUser: async () => ({ data: { user: { id: 'mock' } } }) },
  from(table) {
    const filters = {};
    let patch;
    return {
      select() { return this; },
      eq(k, v) { filters[k] = v; return this; },
      update(v) { patch = v; return this; },
      async maybeSingle() {
        if (table === 'profiles') return { data: { data: { role: 'user' } } };
        if (unavailable) return { error: new Error('db unavailable') };
        if (!patch) return { data: { n: count } };
        if (filters.n !== count) return { data: null };
        count = patch.n;
        return { data: { id: filters.id } };
      }
    };
  }
};
const src = readFileSync(new URL('../server/ai/index.ts', import.meta.url), 'utf8');
runInNewContext(stripTypeScriptTypes(src.replace(/^import .*$/gm, '')), {
  Response, createClient: () => db, crypto, TextEncoder, AbortSignal, setTimeout: (fn) => fn(),
  Deno: { env: { get: () => 'mock' }, serve: fn => { handler = fn; } },
  fetch: async () => { calls++; return Response.json({ content: [{ text: 'ok' }] }); }
});
async function call() {
  return (await handler(new Request('https://example.invalid', {
    method: 'POST', body: JSON.stringify({ action: 'desc' })
  }))).status;
}
assert.deepEqual((await Promise.all([call(), call()])).sort(), [200, 429]);
assert.equal(count, 15);
unavailable = true;
assert.equal(await call(), 500);
assert.equal(calls, 1);
console.log('4/4');
