// File storage on Cloudflare R2 (replaces Supabase Storage when the admin turns cfg.r2 on).
// Every call is authenticated with the user's own Supabase session token, checked against Supabase Auth.
// media = public (served from media.ejari.site); kyc / tpic / svmedia / cvs = private (only through /api/dl).
import { SB, KEY } from './icon.js';

const BUCKET = { media: 'MEDIA', kyc: 'KYC', tpic: 'TPIC', svmedia: 'SVMEDIA', cvs: 'CVS' };
const MAXB = { media: 30 * 1048576, kyc: 6 * 1048576, tpic: 4 * 1048576, svmedia: 26 * 1048576, cvs: 6 * 1048576 };
const OKTYPE = {
  media: /^(image\/(jpeg|png|webp|gif)|video\/(mp4|quicktime|webm))$/,
  kyc: /^image\/(jpeg|png)$/, tpic: /^image\/(jpeg|png)$/,
  svmedia: /^(image\/(jpeg|png)|video\/(mp4|quicktime|webm))$/,
  cvs: /^(application\/pdf|image\/(jpeg|png))$/,
};
const PATH = /^[A-Za-z0-9_-]{1,64}(\/[A-Za-z0-9._-]{1,80}){1,3}$/;
const json = (o, s) => new Response(JSON.stringify(o), { status: s || 200, headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' } });

export function cleanPath(p) {
  p = String(p || '');
  if (!PATH.test(p) || p.includes('..')) return '';
  return p;
}

// Returns the Supabase user id for the bearer token, or ''.
export async function authUser(request) {
  const t = (request.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '');
  if (!t || t.length > 4096) return '';
  try {
    const r = await fetch(SB + '/auth/v1/user', { headers: { apikey: KEY, Authorization: 'Bearer ' + t } });
    if (!r.ok) return '';
    const u = await r.json();
    return u && /^[0-9a-f-]{36}$/.test(u.id || '') ? u.id : '';
  } catch (_) { return ''; }
}
async function allowed(token, rpc, args = {}) {
  try {
    const r = await fetch(SB + '/rest/v1/rpc/' + rpc, { method: 'POST', headers: { apikey: KEY, Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' }, body: JSON.stringify(args) });
    return r.ok && (await r.json()) === true;
  } catch (_) { return false; }
}
const isAdmin = token => allowed(token, 'is_admin');
const tok = request => (request.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '');

function pick(ctx, b) {
  const k = Object.prototype.hasOwnProperty.call(BUCKET, b) ? BUCKET[b] : '';
  return k && ctx.env && ctx.env[k] ? ctx.env[k] : null;
}

// POST /api/up?b=<bucket>&p=<path>   body = file bytes
export async function serveUp(ctx) {
  const { request } = ctx, u = new URL(request.url), b = u.searchParams.get('b') || '', p = cleanPath(u.searchParams.get('p'));
  const bk = pick(ctx, b);
  if (!bk || !p) return json({ error: 'bad request' }, 400);
  const uid = await authUser(request);
  if (!uid) return json({ error: 'auth' }, 401);
  const folder = p.split('/')[0];
  // private buckets: the first folder is the uploader's own id. media: own id or a plain folder; 'site' (icons) is admin only.
  if (b !== 'media' && folder !== uid) return json({ error: 'forbidden' }, 403);
  if (b === 'media' && folder === 'site' && !(await isAdmin(tok(request)))) return json({ error: 'forbidden' }, 403);
  const ct = (request.headers.get('Content-Type') || '').split(';')[0].trim().toLowerCase();
  if (!OKTYPE[b].test(ct)) return json({ error: 'type' }, 415);
  const len = Number(request.headers.get('Content-Length') || 0);
  if (len > MAXB[b]) return json({ error: 'size' }, 413);
  const buf = await request.arrayBuffer();
  if (!buf.byteLength || buf.byteLength > MAXB[b]) return json({ error: 'size' }, 413);
  await bk.put(p, buf, { httpMetadata: { contentType: ct, cacheControl: b === 'media' ? 'public, max-age=31536000, immutable' : 'private, no-store' } });
  return json({ ok: true, path: p });
}

// GET /api/dl?b=<private bucket>&p=<path>
export async function serveDl(ctx) {
  const { request } = ctx, u = new URL(request.url), b = u.searchParams.get('b') || '', p = cleanPath(u.searchParams.get('p'));
  if (b === 'media') return json({ error: 'public bucket' }, 400);
  const bk = pick(ctx, b);
  if (!bk || !p) return json({ error: 'bad request' }, 400);
  const uid = await authUser(request);
  if (!uid) return json({ error: 'auth' }, 401);
  if ((b === 'kyc' || b === 'cvs') && p.split('/')[0] !== uid) {
    const token = tok(request);
    if (!(await allowed(token, 'is_staff')) && !(b === 'cvs' && await allowed(token, 'cv_ok', { n: p }))) {
      return json({ error: 'forbidden' }, 403);
    }
  }
  const o = await bk.get(p);
  if (!o) return json({ error: 'not found' }, 404);
  return new Response(o.body, { status: 200, headers: { 'Content-Type': (o.httpMetadata && o.httpMetadata.contentType) || 'application/octet-stream', 'Cache-Control': 'private, no-store', 'X-Content-Type-Options': 'nosniff' } });
}

// POST /api/rm  body {b, ps:[paths]}   owner of the folder, or admin; CVs follow the storage policy for staff and linked employers
export async function serveRm(ctx) {
  const { request } = ctx;
  let j; try { j = await request.json(); } catch (_) { return json({ error: 'bad request' }, 400); }
  const b = String(j && j.b || ''), bk = pick(ctx, b), ps = Array.isArray(j && j.ps) ? j.ps.slice(0, 100).map(cleanPath).filter(Boolean) : [];
  if (!bk || !ps.length) return json({ error: 'bad request' }, 400);
  const uid = await authUser(request);
  if (!uid) return json({ error: 'auth' }, 401);
  let adm = null, n = 0;
  for (const p of ps) {
    let ok = p.split('/')[0] === uid;
    if (!ok) {
      if (adm === null) adm = await allowed(tok(request), b === 'cvs' ? 'is_staff' : 'is_admin');
      ok = adm || (b === 'cvs' && await allowed(tok(request), 'cv_ok', { n: p }));
    }
    if (!ok) continue;
    await bk.delete(p); n++;
  }
  return json({ ok: true, removed: n });
}
