// Old *.pages.dev address -> custom domain (permanent). The service worker script is left alone
// so installed copies can still update; every other path keeps its path and query.
const OLD = 'ejari-iq.pages.dev', NEW = 'https://ejari.site';
// The App Store build runs from this origin and calls /api/* on the site. Calls carry a bearer token, never cookies.
const APP_ORIGIN = 'capacitor://localhost';
const cors = (h) => { h.set('Access-Control-Allow-Origin', APP_ORIGIN); h.append('Vary', 'Origin'); return h; };
export async function onRequest(ctx) {
  const u = new URL(ctx.request.url);
  if (u.hostname === OLD && u.pathname !== '/sw.js') return Response.redirect(NEW + u.pathname + u.search, 301);
  if (!u.pathname.startsWith('/api/') || ctx.request.headers.get('Origin') !== APP_ORIGIN) return ctx.next();
  if (ctx.request.method === 'OPTIONS') {
    const h = cors(new Headers());
    h.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    h.set('Access-Control-Allow-Headers', 'authorization, content-type');
    h.set('Access-Control-Max-Age', '86400');
    return new Response(null, { status: 204, headers: h });
  }
  const r = await ctx.next();
  return new Response(r.body, { status: r.status, statusText: r.statusText, headers: cors(new Headers(r.headers)) });
}
