// EJARI cv-sweep: removes CV files of job applications whose job expired more than 7 days ago.
// Runs daily at 03:10 UTC (pg_cron -> net.http_post), 7 minutes BEFORE public.jobs_sweep() deletes those rows (03:17).
// Idempotent and harmless to call at any time: it only touches files of rows jobs_sweep is about to delete.
import { createClient } from "jsr:@supabase/supabase-js@2";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { "Content-Type": "application/json" } });

Deno.serve(async () => {
  try {
    const cut = Date.now() - 7 * 86400000;
    const { data: jobs, error: e1 } = await db.from("jobs").select("id").lt("data->>ex", String(cut)).limit(500);
    if (e1) throw e1;
    const ids = (jobs || []).map((j: any) => j.id);
    if (!ids.length) return json({ removed: 0 });
    const { data: apps, error: e2 } = await db.from("job_apps").select("data").in("jid", ids).limit(5000);
    if (e2) throw e2;
    const paths = [...new Set((apps || []).map((a: any) => String(a.data?.cv || "")).filter((p: string) => /^[0-9a-f-]{36}\/[A-Za-z0-9._-]{3,120}$/.test(p)))];
    let removed = 0;
    for (let i = 0; i < paths.length; i += 100) {
      const { data, error } = await db.storage.from("cvs").remove(paths.slice(i, i + 100));
      if (error) console.error("cv remove", String(error.message || error)); else removed += (data || []).length;
    }
    return json({ removed, of: paths.length });
  } catch (e) {
    console.error(e);
    return json({ error: String(e) }, 500);
  }
});
