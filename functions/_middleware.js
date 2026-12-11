// Old *.pages.dev address -> custom domain (permanent). The service worker script is left alone
// so installed copies can still update; every other path keeps its path and query.
const OLD = 'ejari-iq.pages.dev', NEW = 'https://ejari.site';
export async function onRequest(ctx) {
  const u = new URL(ctx.request.url);
  if (u.hostname === OLD && u.pathname !== '/sw.js') return Response.redirect(NEW + u.pathname + u.search, 301);
  return ctx.next();
}
