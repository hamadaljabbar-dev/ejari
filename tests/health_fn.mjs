// Unit test for the /api/health monitor endpoint (no network: global fetch is mocked).
import { onRequestGet } from '../functions/api/health.js';
let pass = 0, fail = 0;
const ck = (n, c, d = '') => { c ? pass++ : fail++; console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : ' -- ' + d)); };
const seen = [];
const mock = (impl) => { seen.length = 0; globalThis.fetch = async (u, o) => { seen.push([String(u), o]); return impl(u, o); }; };

mock(async () => new Response('[{"id":"x"}]', { status: 200 }));
let r = await onRequestGet();
let j = await r.json();
ck('healthy: 200 and ok=true', r.status === 200 && j.ok === true && j.db === 'ok' && typeof j.ms === 'number');
ck('never cached', r.headers.get('Cache-Control') === 'no-store');
ck('reads one tiny row with a timeout', /\/rest\/v1\/settings\?select=id&limit=1/.test(seen[0][0]) && !!seen[0][1].signal);
ck('no key or url leaks into the body', !/eyJ|supabase\.co|apikey/i.test(JSON.stringify(j)));

mock(async () => new Response('boom', { status: 500 }));
r = await onRequestGet(); j = await r.json();
ck('database error: 503 and ok=false', r.status === 503 && j.ok === false && j.db === 'error');

mock(async () => { throw new Error('timeout'); });
r = await onRequestGet(); j = await r.json();
ck('database unreachable: 503 and db=down (no crash)', r.status === 503 && j.ok === false && j.db === 'down');

console.log(`${pass}/${pass + fail}`);
process.exit(fail ? 1 : 0);
