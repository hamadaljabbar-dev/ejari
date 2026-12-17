// Health check for uptime monitors: GET /api/health -> 200 {ok:true} when the site and the database answer, 503 otherwise.
// It reads one tiny row with a 4 second timeout and never leaks keys or urls in the body.
import { SB, KEY } from '../_lib/icon.js';
export async function onRequestGet() {
  const t0 = Date.now();
  let db = 'down';
  try {
    const r = await fetch(SB + '/rest/v1/settings?select=id&limit=1', { headers: { apikey: KEY, Authorization: 'Bearer ' + KEY }, signal: AbortSignal.timeout(4000) });
    db = r.ok ? 'ok' : 'error';
  } catch (_) { db = 'down'; }
  const ok = db === 'ok';
  return new Response(JSON.stringify({ ok, db, ms: Date.now() - t0, ts: new Date().toISOString() }), {
    status: ok ? 200 : 503, headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  });
}
