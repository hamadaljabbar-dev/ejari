// The App Store build may call /api/* from capacitor://localhost; nobody else gets CORS headers.
import { onRequest } from '../functions/_middleware.js';
let pass = 0, fail = 0;
const ck = (n, c) => { c ? pass++ : fail++; console.log((c ? 'PASS ' : 'FAIL ') + n); };
const go = (url, o = {}) => onRequest({ request: { url, method: o.m || 'GET', headers: new Headers(o.o ? { Origin: o.o } : {}) }, next: async () => new Response('x', { status: 201, headers: { 'Cache-Control': 'no-store' } }) });
const A = 'Access-Control-Allow-Origin', APP = 'capacitor://localhost', S = 'https://ejari.site';
let r = await go(S + '/api/up', { m: 'OPTIONS', o: APP });
ck('preflight', r.status === 204 && r.headers.get(A) === APP && /authorization/.test(r.headers.get('Access-Control-Allow-Headers')));
r = await go(S + '/api/pub?t=props', { o: APP });
ck('app call keeps status, body, headers', r.status === 201 && r.headers.get(A) === APP && r.headers.get('Cache-Control') === 'no-store' && await r.text() === 'x');
ck('other origins get nothing', !(await go(S + '/api/up', { m: 'OPTIONS', o: 'https://evil.example' })).headers.get(A));
ck('site itself unchanged', !(await go(S + '/api/pub')).headers.get(A));
ck('pages outside /api unchanged', !(await go(S + '/', { o: APP })).headers.get(A));
ck('old domain still redirects', (await go('https://ejari-iq.pages.dev/p/1')).status === 301);
console.log(`${pass}/${pass + fail}`); process.exit(fail ? 1 : 0);
