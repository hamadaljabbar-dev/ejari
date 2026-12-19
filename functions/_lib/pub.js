// Edge-cached read of the PUBLIC tables for visitors who are not logged in.
// It only ever sends the public anon key (never a user token), so what it caches is exactly what any anonymous visitor may read
// (RLS decides that). Logged-in users keep talking to Supabase directly because their views differ (own pending listings etc.).
import { SB, KEY } from './icon.js';
// client name -> [rest object, columns, supports delta (updated_at)]
const T = {
  props: ['props_public', 'id,data,updated_at', 1],
  profiles: ['profiles', 'id,phone,data,updated_at', 1],
  ratings: ['ratings', 'id,data,updated_at', 1],
  vip_ads: ['vip_ads', 'id,data', 0],
  settings: ['settings', 'id,data', 0],
  anns: ['anns', 'id,data', 0],
};
const TTL = 30;
const json = (body, status, extra) => new Response(body, { status, headers: Object.assign({ 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }, extra || {}) });

export async function servePub(ctx, anonKey) {
  const u = new URL(ctx.request.url), t = u.searchParams.get('t') || '';
  const def = Object.prototype.hasOwnProperty.call(T, t) ? T[t] : null;
  if (!def) return json('{"error":"bad table"}', 400);
  const since = u.searchParams.get('since') || '', off = u.searchParams.get('off') || '0';
  if (since && !/^[0-9T:.+\-Z ]{10,40}$/.test(since)) return json('{"error":"bad since"}', 400);
  if (!/^\d{1,7}$/.test(off)) return json('{"error":"bad off"}', 400);
  let q = SB + '/rest/v1/' + def[0] + '?select=' + def[1];
  if (def[2]) {
    if (since) q += '&updated_at=gte.' + encodeURIComponent(since);
    q += '&order=updated_at.asc,id.asc';
  } else {
    q += '&order=id.asc';
  }
  q += '&limit=1000&offset=' + Number(off);
  const k = anonKey || KEY;
  // Explicit edge cache (Cache API): the fetch() cache hints alone did not stop requests reaching Supabase
  const cache = globalThis.caches && globalThis.caches.default;
  const ck = new Request('https://pub-cache.ejari.site/' + t + '?since=' + encodeURIComponent(since) + '&off=' + Number(off));
  if (cache) { try { const hit = await cache.match(ck); if (hit) return hit; } catch (_) {} }
  try {
    const r = await fetch(q, { headers: { apikey: k, Authorization: 'Bearer ' + k }, cf: { cacheTtlByStatus: { 200: TTL, "201-599": -1 }, cacheEverything: true } });
    if (!r.ok) return json('{"error":"upstream"}', 502);
    const body = await r.text();
    if (!Array.isArray(JSON.parse(body))) return json('{"error":"upstream"}', 502);
    const res = json(body, 200, { 'Cache-Control': 'public, max-age=10, s-maxage=' + TTL });
    if (cache) { const put = cache.put(ck, res.clone()).catch(() => {}); if (ctx.waitUntil) ctx.waitUntil(put); else await put; }
    return res;
  } catch (_) { return json('{"error":"net"}', 502); }
}
