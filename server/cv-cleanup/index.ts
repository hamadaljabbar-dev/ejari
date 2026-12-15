// Scheduled server-to-server call only. No paths are accepted from the request.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { AwsClient } from "npm:aws4fetch@1.0.20";
import { drain } from "./drain.ts";

const env = (key: string) => Deno.env.get(key) || "";
Deno.serve(async req => {
  const secret = env("CV_CLEANUP_SECRET");
  if (req.method !== "POST" || !secret || req.headers.get("x-cleanup-secret") !== secret)
    return new Response(null, { status: 403 });
  try {
    const db = createClient(env("SUPABASE_URL"), env("SUPABASE_SERVICE_ROLE_KEY"), { auth: { persistSession: false } });
    const mode = env("CV_CLEANUP_MODE");
    if (!["supabase", "both"].includes(mode)) throw new Error("configure_storage");
    const account = env("CV_R2_ACCOUNT"), bucket = env("CV_R2_BUCKET");
    const accessKeyId = env("CV_R2_KEY"), secretAccessKey = env("CV_R2_SECRET");
    if (mode === "both" && (!/^[a-f0-9]{32}$/.test(account) || !/^[a-z0-9-]{3,63}$/.test(bucket) || !accessKeyId || !secretAccessKey))
      throw new Error("configure_r2");
    const r2 = mode === "both" ? new AwsClient({ accessKeyId, secretAccessKey, service: "s3", region: "auto", retries: 1 }) : null;
    const queue = () => db.from("cv_cleanup_queue");
    const batch = await queue().select("path,queued_at").lte("retry_after", new Date().toISOString()).order("retry_after").limit(25);
    if (batch.error) throw batch.error;
    const result = await drain(batch.data, {
      async inUse(path) {
        const r = await db.from("job_apps").select("id").eq("data->>cv", path).limit(1);
        if (r.error) throw r.error;
        return r.data.length > 0;
      },
      async remove(path) {
        if (r2) {
          const r = await r2.fetch(`https://${account}.r2.cloudflarestorage.com/${bucket}/${path}`, { method: "DELETE", redirect: "error" });
          if (!r.ok) throw new Error("storage");
        }
        const r = await db.storage.from("cvs").remove([path]);
        if (r.error) throw r.error;
      },
      async finish(item, retry) {
        const q = retry ? queue().update({ retry_after: new Date(Date.now() + 3600000).toISOString() }) : queue().delete();
        const r = await q.eq("path", item.path).eq("queued_at", item.queued_at);
        if (r.error) throw r.error;
      }
    });
    return Response.json(result, { status: result.failed ? 503 : 200 });
  } catch {
    return Response.json({ error: "cleanup_failed" }, { status: 503 });
  }
});
