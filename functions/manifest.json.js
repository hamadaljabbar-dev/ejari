// Serves manifest.json with the admin-chosen splash background colour (settings.cfg.splashBg); falls back to the static file.
// Same PUBLIC anon key as functions/_lib/icon.js (settings are readable by everyone, RLS settings_read).
const SB = 'https://ekwbasxspwqynfelyhkr.supabase.co';
const KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImVrd2Jhc3hzcHdxeW5mZWx5aGtyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUyMDczMzAsImV4cCI6MjExMDc4MzMzMH0.aZP-buku2UZ5Lo6td7wqOkHHIe26xSAOiXxbOFQR6WM';

export async function applyBg(manifestText, color) {
  if (typeof color !== 'string' || !/^#[0-9a-fA-F]{6}$/.test(color)) return manifestText;
  const m = JSON.parse(manifestText);
  m.background_color = color;
  return JSON.stringify(m);
}

export async function onRequestGet(ctx) {
  const { request, env } = ctx;
  const base = await env.ASSETS.fetch(request);
  try {
    const r = await fetch(SB + '/rest/v1/settings?id=eq.main&select=bg:data->cfg->>splashBg', {
      headers: { apikey: KEY, Authorization: 'Bearer ' + KEY },
      cf: { cacheTtl: 120, cacheEverything: true },
    });
    if (r.ok) {
      const rows = await r.json();
      const out = await applyBg(await base.clone().text(), rows && rows[0] && rows[0].bg);
      return new Response(out, { headers: { 'Content-Type': 'application/manifest+json; charset=utf-8', 'Cache-Control': 'public, max-age=300' } });
    }
  } catch (_) { /* fall through to the static manifest */ }
  return base;
}
