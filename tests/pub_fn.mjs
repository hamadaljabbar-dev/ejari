// Unit test for the Cloudflare Pages public-read cache function (no network: global fetch is mocked).
import { servePub } from '../functions/_lib/pub.js';
let pass = 0, fail = 0;
const ck = (n, c, d = '') => { c ? pass++ : fail++; console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : ' -- ' + d)); };
const seen = [];
const mock = (status = 200, body = '[{"id":"1","data":{}}]', boom = false) => { seen.length = 0; globalThis.fetch = async (u, o) => { seen.push([String(u), o]); if (boom) throw new Error('net'); return new Response(body, { status }); }; };
const call = (qs, hdr) => servePub({ request: new Request('https://ejari.site/api/pub?' + qs, { headers: hdr || {} }) });

mock();
let r = await call('t=secrets');
ck('unknown table -> 400', r.status === 400 && !seen.length);
r = await call('t=__proto__');
ck('prototype key -> 400', r.status === 400 && !seen.length);
r = await call('t=props&since=1;drop');
ck('bad since -> 400', r.status === 400 && !seen.length);
r = await call('t=props&off=-1');
ck('bad offset -> 400', r.status === 400 && !seen.length);
r = await call('t=props&since=2026-12-13T00:00:00.123%2B00:00&off=1000');
const q = seen[0] && seen[0][0];
ck('props reads the public view with delta + paging', r.status === 200 && q.includes('/rest/v1/props_public?select=id,data,updated_at') && q.includes('updated_at=gte.2026-12-13T00%3A00%3A00.123%2B00%3A00') && q.includes('order=updated_at.asc,id.asc') && q.includes('limit=1000&offset=1000'), q);
const h = seen[0][1].headers;
ck('only the anon key is sent, never the visitor token', h.apikey === h.Authorization.replace('Bearer ', '') && !/user-token/.test(JSON.stringify(h)));
seen.length = 0;
r = await call('t=settings', { Authorization: 'Bearer user-token', Cookie: 'a=b' });
ck('visitor Authorization/cookie are not forwarded', !JSON.stringify(seen[0][1].headers).includes('user-token') && !('Cookie' in seen[0][1].headers));
ck('settings (no delta) has no updated_at filter', !seen[0][0].includes('updated_at'));
ck('response is edge-cacheable', r.headers.get('Cache-Control').includes('s-maxage=30') && seen[0][1].cf.cacheEverything === true);
ck('stable ordering without delta', seen[0][0].includes('order=id.asc'));
ck('only successful reads cached', seen[0][1].cf.cacheTtlByStatus['201-599'] === -1);
for (const body of ['<html>', '{"error":true}']) {
  mock(200, body);
  r = await call('t=settings&off=0001');
  ck('invalid payload fails closed', r.status === 502 && r.headers.get('cache-control') === 'no-store');
  ck('normalized offset', seen[0][0].endsWith('offset=1'));
}
mock(500);
r = await call('t=props');
ck('upstream error -> 502 (client falls back)', r.status === 502);
mock(200, '[]', true);
r = await call('t=props');
ck('network error -> 502', r.status === 502);
// edge cache: the second identical read within the TTL must not reach Supabase (load test showed every request passing through)
{
  const store = new Map(), waits = [];
  globalThis.caches = { default: { match: async (k) => { const v = store.get(k.url); return v ? v.clone() : undefined; }, put: async (k, v) => { store.set(k.url, v); } } };
  const ctx = (qs) => ({ request: new Request('https://ejari.site/api/pub?' + qs), waitUntil: (p) => waits.push(p) });
  mock(200, '[{"id":"9","data":{}}]');
  const a = await servePub(ctx('t=settings')); await Promise.all(waits);
  const b = await servePub(ctx('t=settings'));
  ck('edge cache: repeat read served from cache, Supabase hit once', seen.length === 1 && a.status === 200 && b.status === 200 && (await b.text()).includes('"9"'), seen.length);
  await servePub(ctx('t=settings&off=1000')); await Promise.all(waits);
  ck('edge cache: different query is a different entry', seen.length === 2);
  mock(500); store.clear();
  await servePub(ctx('t=props')); await Promise.all(waits);
  ck('edge cache: errors are not stored', store.size === 0);
  delete globalThis.caches;
}
console.log(`${pass}/${pass + fail}`);
process.exit(fail ? 1 : 0);
