// Serves the static home-screen icons (official brand logo).
// The key below is the PUBLIC anon key (it is already shipped inside the app); settings are readable by everyone (RLS settings_read).
export const SB = 'https://ekwbasxspwqynfelyhkr.supabase.co';
export const KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImVrd2Jhc3hzcHdxeW5mZWx5aGtyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUyMDczMzAsImV4cCI6MjExMDc4MzMzMH0.aZP-buku2UZ5Lo6td7wqOkHHIe26xSAOiXxbOFQR6WM';
const OK = SB + '/storage/v1/object/public/media/site/';
const OK2 = 'https://media.ejari.site/site/';
const MAP = { 'app-192.png': 'a192', 'app-512.png': 'a512', 'app-maskable-512.png': 'm512', 'app-180.png': 'a180' };

export async function serveIcon(ctx, name) {
  // The home-screen icons are fixed to the official brand logo (no admin override).
  return ctx.env.ASSETS.fetch(ctx.request);
}
