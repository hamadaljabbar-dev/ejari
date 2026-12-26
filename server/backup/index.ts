// EJARI daily backup: dumps the data tables to a private storage bucket. Called by pg_cron (x-hook secret).
// Skipped on purpose: secrets (push_kv, secret), one-time codes and rate-limit logs (otp*, login_fail, promo_try,
// wallet_redeem_fail), caches and send-dedup tables (ai_cache, ai_usage, track_seen, ss_sent, wm_sent, wr_sent), errlog.
import { createClient } from "jsr:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const TABLES = [
  // money first
  "wallets", "wallet_tx", "wallet_codes", "pays", "vid_codes", "vid_state",
  // people and listings
  "profiles", "props", "wants", "apps", "ratings", "vip_ads", "searches", "seen",
  "cars", "car_dealers", "car_alerts", "cars_rp", "market", "market_rp",
  "jobs", "job_apps", "stories", "story_rp", "story_seen", "story_trash",
  "ln_posts", "ln_priv", "ln_req", "ln_chat",
  // messages and notifications
  "msgs", "dms", "reads", "notifs", "push_subs",
  // services and delivery
  "svc", "sv_offers", "sv_msgs", "sv_loc", "techs", "dlv_providers", "dlv_orders", "m24_places", "m24_reports",
  // support, admin, settings
  "reports", "fb", "anns", "settings", "logs", "activity", "pstats", "contract_purge", "teaser_cards", "teaser_guesses",
];
const KEEP = 14;

async function dump(t: string) {
  const rows: unknown[] = [];
  for (let from = 0; ; from += 1000) {
    const { data, error } = await db.from(t).select("*").range(from, from + 999);
    if (error) throw new Error(t + ": " + error.message);
    rows.push(...(data || []));
    if (!data || data.length < 1000) break;
  }
  return rows;
}

Deno.serve(async (req) => {
  try {
    const { data: h } = await db.from("push_kv").select("v").eq("k", "backup_hook").single();
    if (!h || req.headers.get("x-hook") !== h.v) return new Response(JSON.stringify({ error: "forbidden" }), { status: 403 });
    const out: Record<string, unknown> = { exported_at: new Date().toISOString() };
    const counts: Record<string, number> = {};
    const failed: Record<string, string> = {};
    // one table failing must not lose the backup of all the others
    for (const t of TABLES) {
      try { const r = await dump(t); out[t] = r; counts[t] = r.length; } catch (e) { failed[t] = String(e); console.error(e); }
    }
    if (Object.keys(failed).length) out._failed = failed;
    const name = "backup-" + new Date().toISOString().slice(0, 10) + ".json";
    const body = new Blob([JSON.stringify(out)], { type: "application/json" });
    const up = await db.storage.from("backups").upload(name, body, { upsert: true, contentType: "application/json" });
    if (up.error) throw new Error("upload: " + up.error.message);
    // keep only the newest KEEP files
    const { data: files } = await db.storage.from("backups").list("", { limit: 200, sortBy: { column: "name", order: "desc" } });
    const old = (files || []).filter((f) => /^backup-.*\.json$/.test(f.name)).slice(KEEP).map((f) => f.name);
    if (old.length) await db.storage.from("backups").remove(old);
    return new Response(JSON.stringify({ ok: true, file: name, bytes: body.size, counts, failed, removed: old.length }), { headers: { "Content-Type": "application/json" } });
  } catch (e) {
    console.error(e);
    return new Response(JSON.stringify({ error: String(e) }), { status: 500 });
  }
});
