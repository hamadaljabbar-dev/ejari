// Sitemap of the public listing pages (/p/<id>). Reads with the PUBLIC anon key; RLS (props_read) returns only approved, non-hidden listings.
const SB = 'https://ekwbasxspwqynfelyhkr.supabase.co';
const KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImVrd2Jhc3hzcHdxeW5mZWx5aGtyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUyMDczMzAsImV4cCI6MjExMDc4MzMzMH0.aZP-buku2UZ5Lo6td7wqOkHHIe26xSAOiXxbOFQR6WM';

export function xml(rows, origin) {
  const u = (rows || []).filter(r => r && /^\d{6,16}$/.test(String(r.id))).map(r => {
    const d = r.updated_at && !isNaN(Date.parse(r.updated_at)) ? new Date(r.updated_at).toISOString().slice(0, 10) : '';
    return `  <url><loc>${origin}/p/${r.id}</loc>${d ? `<lastmod>${d}</lastmod>` : ''}</url>`;
  });
  return `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${u.join('\n')}\n</urlset>\n`;
}

export async function onRequestGet(ctx) {
  const origin = new URL(ctx.request.url).origin;
  let rows = [];
  try {
    const r = await fetch(SB + '/rest/v1/props?select=id,updated_at&order=updated_at.desc&limit=1000', { headers: { apikey: KEY, Authorization: 'Bearer ' + KEY }, cf: { cacheTtl: 600, cacheEverything: true } });
    if (r.ok) rows = await r.json();
  } catch (_) { /* empty sitemap */ }
  return new Response(xml(rows, origin), { headers: { 'Content-Type': 'application/xml; charset=utf-8', 'Cache-Control': 'public, max-age=3600' } });
}
