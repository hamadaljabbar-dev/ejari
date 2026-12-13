// Public listing page. For people it is a link preview + redirect; for crawlers (Google, WhatsApp, Telegram...) it is a real, indexable page.
// Link preview for a shared listing: /p/<id> returns a tiny page with Open Graph tags (title, price, photo) so WhatsApp / Telegram /
// Facebook show a rich card, then sends the visitor to the app at /?p=<id>.
// Reads with the PUBLIC anon key; RLS (props_read) only returns approved, non-hidden listings. Any failure -> generic card + redirect.
const SB = 'https://ekwbasxspwqynfelyhkr.supabase.co';
const KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImVrd2Jhc3hzcHdxeW5mZWx5aGtyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUyMDczMzAsImV4cCI6MjExMDc4MzMzMH0.aZP-buku2UZ5Lo6td7wqOkHHIe26xSAOiXxbOFQR6WM';
const IMG = SB + '/storage/v1/object/public/media/', IMG2 = 'https://media.ejari.site/';
const TYPE = { apt: 'شقة', annex: 'مشتمل', house: 'بيت', farm: 'مزرعة', shop: 'محل', store: 'مخزن', land: 'قطعة أرض', mall: 'مجمع تجاري', complex: 'مجمع سكني' };
const LEG = { housesale: ['house', 'sale'], aptsale: ['apt', 'sale'], farm: ['farm', 'sale'], farmrent: ['farm', 'rent'], store: ['store', 'rent'], shop: ['shop', 'rent'], land: ['land', 'sale'], complex: ['complex', 'sale'], house: ['house', 'rent'], apt: ['apt', 'rent'] };

export const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

export const isBot = ua => /bot|crawl|spider|slurp|facebookexternalhit|whatsapp|telegram|twitter|slack|discord|linkedin|pinterest|embedly|preview|google|bing|yandex|duckduck|baidu/i.test(String(ua || ''));

export function card(p, id, origin, bot) {
  let body = '', ld = '', title = 'إيجاري — عقارات العراق', desc = 'تصفّح البيوت والشقق والمحلات للإيجار والبيع بكل المحافظات.', img = origin + '/icons/app-512.png';
  if (p && typeof p === 'object') {
    const leg = LEG[p.t] || [p.t, 'rent'], kind = TYPE[leg[0]] || '', pp = p.pp || leg[1];
    const price = +p.price > 0 ? Number(p.price).toLocaleString('en') + ' د.ع' : '';
    const t = String(p.title || '').slice(0, 80);
    title = [t, kind && kind + (pp === 'sale' ? ' للبيع' : ' للإيجار'), price].filter(Boolean).join(' — ') || title;
    desc = [p.gov, p.city, +p.size > 0 ? p.size + ' م²' : ''].filter(Boolean).join(' · ') || desc;
    const ph = [p.photo, p.thumb, Array.isArray(p.photos) ? p.photos[0] : ''].find(u => typeof u === 'string' && (u.startsWith(IMG) || u.startsWith(IMG2)));
    if (ph) img = ph;
    if (bot) {
      const url0 = origin + '/p/' + id, loc = [p.city, p.gov].filter(Boolean).join('، ');
      const ds = p.desc && p.desc !== '-' ? String(p.desc).slice(0, 600) : '';
      body = `<main><h1>${esc(title)}</h1>${ph ? `<img src="${esc(img)}" alt="${esc(p.title || '')}" width="640">` : ''}<p>${esc([kind && kind + (pp === 'sale' ? ' للبيع' : ' للإيجار'), price, loc].filter(Boolean).join(' · '))}</p>${+p.size > 0 ? `<p>المساحة: ${esc(p.size)} م²</p>` : ''}${ds ? `<p>${esc(ds)}</p>` : ''}</main>`;
      const o = { '@context': 'https://schema.org', '@type': 'RealEstateListing', name: String(p.title || title).slice(0, 110), url: url0, image: img, description: ds || desc,
        offers: { '@type': 'Offer', price: +p.price > 0 ? +p.price : undefined, priceCurrency: 'IQD' }, address: { '@type': 'PostalAddress', addressLocality: p.city || undefined, addressRegion: p.gov || undefined, addressCountry: 'IQ' } };
      if (+p.ts > 0) o.datePosted = new Date(+p.ts).toISOString();
      ld = `<script type="application/ld+json">${JSON.stringify(o).replace(/</g, '\\u003c')}</script>`;
    }
  }
  const url = origin + '/p/' + id, go = '/?p=' + id;
  return `<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><title>${esc(title)}</title>
<meta name="viewport" content="width=device-width,initial-scale=1">${bot && p ? `<link rel="canonical" href="${esc(url)}">` : '<meta name="robots" content="noindex">'}
<meta property="og:type" content="website"><meta property="og:site_name" content="إيجاري"><meta property="og:title" content="${esc(title)}">
<meta property="og:description" content="${esc(desc)}"><meta property="og:image" content="${esc(img)}"><meta property="og:url" content="${esc(url)}">
<meta name="twitter:card" content="summary_large_image"><meta name="twitter:title" content="${esc(title)}"><meta name="twitter:image" content="${esc(img)}">
${bot ? '' : `<meta http-equiv="refresh" content="0;url=${go}">`}${ld}</head><body>${body}${bot ? '' : `<script>location.replace(${JSON.stringify(go)})</script>`}<a href="${go}">${bot ? 'افتح الإعلان في تطبيق إيجاري' : esc(title)}</a></body></html>`;
}

export async function onRequestGet(ctx) {
  const id = String(ctx.params.id || ''), origin = new URL(ctx.request.url).origin;
  if (!/^\d{6,16}$/.test(id)) return Response.redirect(origin + '/', 302);
  let p = null;
  try {
    const r = await fetch(SB + '/rest/v1/props?id=eq.' + id + '&select=data', { headers: { apikey: KEY, Authorization: 'Bearer ' + KEY }, cf: { cacheTtl: 120, cacheEverything: true } });
    if (r.ok) { const rows = await r.json(); p = rows && rows[0] && rows[0].data; }
  } catch (_) { /* generic card */ }
  return new Response(card(p, id, origin, isBot(ctx.request.headers.get('User-Agent'))), { headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'public, max-age=300', 'Vary': 'User-Agent' } });
}
