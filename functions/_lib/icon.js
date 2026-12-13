// Serves the home-screen icons from the image the admin uploaded (settings.cfg.icons), falling back to the static files.
// The key below is the PUBLIC anon key (it is already shipped inside the app); settings are readable by everyone (RLS settings_read).
export const SB = 'https://ekwbasxspwqynfelyhkr.supabase.co';
export const KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImVrd2Jhc3hzcHdxeW5mZWx5aGtyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUyMDczMzAsImV4cCI6MjExMDc4MzMzMH0.aZP-buku2UZ5Lo6td7wqOkHHIe26xSAOiXxbOFQR6WM';
const OK = SB + '/storage/v1/object/public/media/site/';
const OK2 = 'https://media.ejari.site/site/';
const MAP = { 'app-192.png': 'a192', 'app-512.png': 'a512', 'app-maskable-512.png': 'm512', 'app-180.png': 'a180' };

export async function serveIcon(ctx, name) {
  const { request, env } = ctx;
  try {
    const r = await fetch(SB + '/rest/v1/settings?id=eq.main&select=icons:data->cfg->icons', {
      headers: { apikey: KEY, Authorization: 'Bearer ' + KEY },
      cf: { cacheTtl: 120, cacheEverything: true },
    });
    if (r.ok) {
      const rows = await r.json();
      const url = rows && rows[0] && rows[0].icons && rows[0].icons[MAP[name]];
      if (typeof url === 'string' && (url.startsWith(OK) || url.startsWith(OK2))) {
        const img = await fetch(url, { cf: { cacheTtl: 3600, cacheEverything: true } });
        if (img.ok) return new Response(img.body, { headers: { 'Content-Type': 'image/png', 'Cache-Control': 'public, max-age=300' } });
      }
    }
  } catch (_) { /* fall through to the static icon */ }
  return env.ASSETS.fetch(request);
}
