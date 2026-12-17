import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const J = (o: unknown, s = 200) =>
  new Response(JSON.stringify(o), { status: s, headers: { ...cors, "Cache-Control": "no-store", "Content-Type": "application/json" } });
const env = (k: string) => Deno.env.get(k) || "";
const APP_URL = env("APP_URL") || "https://ejari-iq.pages.dev";
const db = () => createClient(env("SUPABASE_URL"), env("SUPABASE_SERVICE_ROLE_KEY"));

// ---- HS256 JWT helpers (for ZainCash) ----
const te = new TextEncoder();
const b64u = (b: Uint8Array) => btoa(String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const b64us = (s: string) => b64u(te.encode(s));
async function hmac(secret: string, data: string) {
  const key = await crypto.subtle.importKey("raw", te.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return new Uint8Array(await crypto.subtle.sign("HMAC", key, te.encode(data)));
}
async function jwtSign(payload: Record<string, unknown>, secret: string) {
  const h = b64us(JSON.stringify({ alg: "HS256", typ: "JWT" }));
  const p = b64us(JSON.stringify(payload));
  return `${h}.${p}.${b64u(await hmac(secret, `${h}.${p}`))}`;
}
async function jwtVerify(token: string, secret: string) {
  const [h, p, s] = token.split(".");
  if (!h || !p || !s) throw new Error("malformed");
  if (s !== b64u(await hmac(secret, `${h}.${p}`))) throw new Error("bad signature");
  return JSON.parse(atob(p.replace(/-/g, "+").replace(/_/g, "/")));
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  let body: Record<string, unknown> = {};
  try { body = await req.json(); } catch { /* ignore */ }
  const action = body.action;
  const sb = db();

  const ZC = {
    mid: env("ZAINCASH_MERCHANT_ID"),
    msisdn: env("ZAINCASH_MSISDN"),
    secret: env("ZAINCASH_SECRET"),
    base: env("ZAINCASH_ENV") === "prod" ? "https://api.zaincash.iq" : "https://test.zaincash.iq",
  };
  const zcReady = !!(ZC.mid && ZC.msisdn && ZC.secret);
  // Qi needs a merchant contract + endpoint; stays in demo until QI_* secrets are set.
  const qiReady = !!(env("QI_MERCHANT_ID") && env("QI_SECRET") && env("QI_BASE"));

  try {
    if (action === "init") {
      // must be a signed-in, non-banned user; the payer identity comes from the token, never from the body
      const tok = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
      const { data: au } = await sb.auth.getUser(tok);
      if (!au?.user) return J({ error: "auth" }, 401);
      const { data: pf } = await sb.from("profiles").select("phone,data").eq("id", au.user.id).maybeSingle();
      if (!pf || Number((pf.data as Record<string, unknown>)?.ban) === 1) return J({ error: "auth" }, 401);
      const { count: recent } = await sb.from("pays").select("id", { count: "exact", head: true })
        .eq("data->>user", pf.phone).gt("data->>ts", String(Date.now() - 3600e3));
      if ((recent || 0) >= 5) return J({ error: "rate" }, 429);
      const amount = Math.floor(Number(body.amount) || 0);
      const name = String(body.name || "").slice(0, 80);
      const phone = String(body.phone || "");
      const user = String(pf.phone);
      const gateway = body.gateway === "qi" ? "qi" : "zaincash";
      if (amount < 1000 || !name || !/^07\d{9}$/.test(phone)) return J({ error: "invalid" }, 400);
      const ref = "P" + Date.now() + Math.random().toString(36).slice(2, 6);
      const days = Math.max(1, Math.floor(amount / 5000));
      await sb.from("pays").insert({
        id: ref,
        data: { ref, user, amt: amount, name, phone, gateway, days, st: "بالانتظار", at: new Date().toISOString().slice(0, 10), ts: Date.now() },
      });
      const redirect = `${APP_URL}/?pay=1`;

      if (gateway === "zaincash" && zcReady) {
        const now = Math.floor(Date.now() / 1000);
        const token = await jwtSign(
          { amount, serviceType: "EJARI VIP", msisdn: ZC.msisdn, orderId: ref, redirectUrl: redirect, iat: now, exp: now + 4 * 3600 },
          ZC.secret,
        );
        const r = await fetch(`${ZC.base}/transaction/init`, {
          method: "POST", headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ token, merchantId: ZC.mid, lang: "ar" }), signal: AbortSignal.timeout(15000),
        });
        const d = await r.json().catch(() => ({}));
        if (!r.ok || !d.id) return J({ error: "gateway_failed" }, 502);
        return J({ url: `${ZC.base}/transaction/pay?id=${d.id}`, ref, demo: false, gateway });
      }

      if (gateway === "qi" && qiReady) {
        // Placeholder for Qi hosted-checkout. Fill with Qi's real endpoint + signing when onboarded.
        return J({ error: "qi_not_configured" }, 501);
      }

      // Demo mode (no live keys yet): simulate the gateway with a return to the app.
      return J({ url: `${APP_URL}/?pay=1&ref=${ref}&demo=1`, ref, demo: true, gateway });
    }

    if (action === "verify") {
      let ref = body.ref ? String(body.ref) : "";
      let paid = false;
      const token = body.token ? String(body.token) : "";
      if (token && zcReady) {
        const d = await jwtVerify(token, ZC.secret);
        ref = String(d.orderid || d.orderId || d.order_id || ref);
        paid = d.status === "success";
      }
      if (!ref) return J({ error: "no_ref" }, 400);
      const { data: rows } = await sb.from("pays").select("id,data").eq("id", ref).limit(1);
      const rec = rows?.[0] as { data: Record<string, unknown> } | undefined;
      if (!rec) return J({ error: "not_found" }, 404);
      const p = rec.data as Record<string, unknown>;
      // Demo approval only when ALLOW_DEMO_PAY=1 and the gateway has no live keys; once keys are set,
      // a client-sent "demo" flag must never mark a payment as paid.
      const live = (p.gateway === "zaincash" && zcReady) || (p.gateway === "qi" && qiReady);
      if (body.demo && !live && env("ALLOW_DEMO_PAY") === "1") paid = true; // off in production: demo approval would give free VIP ads
      if (paid && p.st !== "مدفوع") {
        p.st = "مدفوع";
        await sb.from("pays").update({ data: p }).eq("id", ref);
        const id = Date.now();
        await sb.from("vip_ads").insert({
          id: String(id),
          data: { id, name: p.name, phone: p.phone, amt: p.amt, exp: Date.now() + (Number(p.days) || 1) * 864e5 },
        });
      }
      return J({ ok: true, paid: p.st === "مدفوع", ref, st: p.st });
    }

    return J({ error: "unknown_action" }, 400);
  } catch (e) {
    return J({ error: "server" }, 500);
  }
});
