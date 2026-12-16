// Edge-cached read of the PUBLIC tables for visitors who are not logged in.
// It only ever sends the public anon key (never a user token), so what it caches is exactly what any anonymous visitor may read
// (RLS decides that). Logged-in users keep talking to Supabase directly because their views differ (own pending listings etc.).
import { SB, KEY } from './icon.js';
// client name -> [rest object, columns, supports delta (updated_at)]
const T = {
  props: ['rpc/public_props_list', 'p_offset=0&p_limit=1000', 0, 'p_since'],
  profiles: ['rpc/public_profiles_list', 'p_offset=0&p_limit=1000', 0],
  ratings: ['rpc/public_ratings_list', 'p_offset=0&p_limit=1000', 0],
  settings: ['settings', 'id,data', 0],
  anns: ['anns', 'id,data', 0],
};
const TTL = 30;
const json = (body, status, extra) => new Response(body, { status, headers: Object.assign({ 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }, extra || {}) });

// Only the first anonymous page of these five collections can be combined.
// Keep a single bounded, already-validated string per warm worker. Never share
// request objects, pending fetches, credentials or per-user responses.
const HOME = ['profiles', 'props', 'ratings', 'settings', 'anns'];
const HOT_MS = 5000;
let snapshot;
async function home() {
  const now = Date.now();
  const headers = { 'Cache-Control': 'public, max-age=5, s-maxage=5' };
  if (snapshot && snapshot.until > now) return json(snapshot.body, 200, headers);
  try {
    const parts = await Promise.all(HOME.map(async name => {
      const rows = await readRows(T[name], '', '0', KEY, TTL - HOT_MS / 1000);
      return JSON.stringify(name) + ':' + rows;
    }));
    const body = '{' + parts.join(',') + '}';
    if (body.length <= 1024 * 1024) snapshot = { body, until: now + HOT_MS };
    return json(body, 200, headers);
  } catch (_) {
    return json('{"error":"upstream"}', 502);
  }
}

export async function servePub(ctx, anonKey) {
  const u = new URL(ctx.request.url), t = u.searchParams.get('t') || '';
  if (t === 'home') {
    if (u.search !== '?t=home') return json('{"error":"bad query"}', 400);
    return home();
  }
  const def = Object.prototype.hasOwnProperty.call(T, t) ? T[t] : null;
  if (!def) return json('{"error":"bad table"}', 400);
  const since = u.searchParams.get('since') || '', off = u.searchParams.get('off') || '0';
  if (since && !/^[0-9T:.+\-Z ]{10,40}$/.test(since)) return json('{"error":"bad since"}', 400);
  if (!/^\d{1,7}$/.test(off)) return json('{"error":"bad off"}', 400);
  try {
    const body = await readRows(def, since, off, anonKey || KEY, TTL);
    return json(body, 200, { 'Cache-Control': 'public, max-age=10, s-maxage=' + TTL });
  } catch (_) { return json('{"error":"upstream"}', 502); }
}

async function readRows(def, since, off, k, ttl) {
  const rpc = def[0].startsWith('rpc/');
  let q = SB + '/rest/v1/' + def[0] + (rpc ? '?' + def[1].replace('p_offset=0', 'p_offset=' + Number(off)) : '?select=' + def[1]);
  if (rpc && def[3] && since) q += '&' + def[3] + '=' + encodeURIComponent(since);
  if (!rpc) {
    if (def[2]) {
      if (since) q += '&updated_at=gte.' + encodeURIComponent(since);
      q += '&order=updated_at.asc,id.asc';
    } else q += '&order=id.asc';
    q += '&limit=1000&offset=' + Number(off);
  }
  const r = await fetch(q, {
    headers: { apikey: k, Authorization: 'Bearer ' + k },
    cf: { cacheTtlByStatus: { 200: ttl, '201-599': -1 }, cacheEverything: true },
  });
  if (!r.ok) throw new Error('upstream');
  const body = await r.text();
  const rows = JSON.parse(body);
  if (!Array.isArray(rows)) throw new Error('invalid rows');
  if (def[0] === 'rpc/public_profiles_list' && rows.some(x => !x || typeof x !== 'object' || Object.keys(x).some(k => !['id','phone','data','updated_at'].includes(k)) || !x.data || Object.keys(x.data).some(k => !['phone','un','name','photo','vf'].includes(k)))) throw new Error('invalid public profile');
  if (def[0] === 'rpc/public_props_list' && rows.some(x => !x || typeof x !== 'object' || Object.keys(x).some(k => !['id','data','updated_at'].includes(k)) || !x.data || typeof x.data !== 'object')) throw new Error('invalid public listing');
  if (def[0] === 'rpc/public_ratings_list' && rows.some(x => !x || typeof x !== 'object' || Object.keys(x).some(k => !['id','data','updated_at'].includes(k)) || !x.data || Object.keys(x.data).some(k => !['pid','s','t'].includes(k)))) throw new Error('invalid public rating');
  return JSON.stringify(rows);
}
