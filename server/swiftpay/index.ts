// EJARI × SwiftPayIQ: paid listing publishing (kind "pub"), front-page pinning ("pin"), housing requests ("want"), promotion ("promo"), 25-day renewal ("renew")
// and wallet top-up ("topup", prepaid in-app credit). Any paid kind except topup can also be paid from the wallet balance (body.wallet = 1).
//  - action "init"   (signed-in user): creates a single-use payment link for one of the caller's pending listings.
//                      The amount is computed here from settings (+ a server-verified promo), never taken from the client.
//  - action "status" (signed-in user): returns the caller's payment state for a ref.
//  - POST ?hook=1    (SwiftPayIQ webhook): verifies X-SwiftPay-Signature and marks the payment + listing as paid.
// Secrets: SWIFTPAY_KEY (spi_test_… / spi_live_…). Optional: SWIFTPAY_WEBHOOK_SECRET (whsec_…) to trust signed webhooks directly, SWIFTPAY_BASE.
// Without the webhook secret every payment is confirmed by asking SwiftPay for the link (GET /payment-links/{id}).
import { createClient } from "jsr:@supabase/supabase-js@2";

const env = (k: string) => Deno.env.get(k) || "";
const BASE = env("SWIFTPAY_BASE") || "https://api.swiftpayiq.com/api/v1";
// tolerate a secret saved with stray spaces in its name
const KEY = (env("SWIFTPAY_KEY") || Object.entries(Deno.env.toObject()).find(([k]) => k.trim().toUpperCase() === "SWIFTPAY_KEY")?.[1] || "").trim();
const WHSEC = env("SWIFTPAY_WEBHOOK_SECRET");
const RETURN_URL = env("SWIFTPAY_RETURN_URL") || "https://ejari-iq.pages.dev/?sp=1";
const db = createClient(env("SUPABASE_URL"), env("SUPABASE_SERVICE_ROLE_KEY"), { auth: { persistSession: false } });
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const J = (o: unknown, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { ...cors, "Cache-Control": "no-store", "Content-Type": "application/json" } });
const te = new TextEncoder();
const hex = (b: ArrayBuffer) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");
async function hmacHex(secret: string, msg: string) {
  const k = await crypto.subtle.importKey("raw", te.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return hex(await crypto.subtle.sign("HMAC", k, te.encode(msg)));
}
function safeEq(a: string, b: string) {
  if (a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}
const ji = (v: unknown) => (v === 1 || v === "1" || v === true ? 1 : 0);

const numOr = (v: unknown, d: number) => (v === undefined || v === null || v === "" || isNaN(Number(v)) ? d : Math.max(0, Math.round(Number(v))));
async function priceFor(kind: string, promoCode: string, plan = 0) {
  const { data: s } = await db.from("settings").select("data").eq("id", "main").maybeSingle();
  const cfg = (s?.data?.cfg || {}) as Record<string, unknown>;
  if (kind === "pin") return numOr(cfg.pinPrice, 25000);
  if (kind === "want") return numOr(cfg.wantPrice, 1000);
  if (kind === "topup") { const packs = Array.isArray(cfg.walletPacks) && cfg.walletPacks.length ? cfg.walletPacks.map((x) => numOr(x, 0)) : [10000, 25000, 50000]; return packs.includes(plan) ? plan : 0; }
  if (kind === "renew") return cfg.freeRenew ? 0 : numOr(cfg.renewPrice, 5000);
  if (kind === "promo") return plan === 5 ? numOr(cfg.boost5, 5000) : plan === 10 ? numOr(cfg.boost10, 10000) : plan === 30 ? numOr(cfg.boost30, 25000) : 0;
  if (cfg.freePub) return 0;
  const base = typeof cfg.price === "number" ? cfg.price : 5000;
  if (!promoCode) return base;
  const { data: sec } = await db.from("secret").select("data").eq("id", "main").maybeSingle();
  const real = String(sec?.data?.promo || "");
  if (!real || promoCode !== real) return base;
  const pct = Math.min(100, Math.max(1, Math.round(Number(cfg.promoPct) || 100)));
  return Math.round(base * (100 - pct) / 100);
}

// what a confirmed payment unlocks
const DAY25 = 25 * 864e5;
async function fulfilItem(kind: string, tbl: string, pid: string, user: string, ref: string, plan: number) {
  const ts = Date.now();
  const table = tbl === "m" ? "market" : tbl === "c" ? "cars" : "props";
  const { data: row } = await db.from(table).select("id,data").eq("id", pid).maybeSingle();
  if (!row) return;
  const d = row.data as Record<string, unknown>;
  const upd: Record<string, unknown> = {};
  if (kind === "renew") {
    if (table === "props") upd.rn = ts; else { upd.ex = ts + DAY25; upd.st = "a"; }
    upd.xn = "";
  } else {
    const cur = Math.max(ts, Number(d.bs) || 0);
    upd.bs = cur + plan * 864e5;
  }
  await db.from(table).update({ data: { ...d, ...upd } }).eq("id", row.id);
  await db.from("notifs").insert({ id: crypto.randomUUID(), data: { k: kind === "renew" ? "rn" : "bp", to: user, from: "support", pid, t: String(d.title || d.t || d.mk || "").slice(0, 60), ts } });
}

async function fulfil(kind: string, pid: string, user: string, ref: string, tbl = "p", plan = 0) {
  if (kind === "topup") {
    const { data: r } = await db.rpc("wallet_move", { p_phone: user, p_delta: plan, p_kind: "topup", p_ref: ref, p_note: "شحن رصيد" });
    if (!r?.ok) console.log(JSON.stringify({ wallet_topup_failed: ref, r }));
    else if (!r.dup) await db.from("notifs").insert({ id: crypto.randomUUID(), data: { k: "wt", to: user, from: "support", pid: "", t: String(plan), ts: Date.now() } });
    return;
  }
  if (kind === "renew" || kind === "promo") return fulfilItem(kind, tbl, pid, user, ref, plan);
  const ts = Date.now();
  if (kind === "want") {
    const { data: w } = await db.from("wants").select("id,data").eq("id", pid).maybeSingle();
    if (w) await db.from("wants").update({ data: { ...(w.data as Record<string, unknown>), paid: 1, payRef: ref } }).eq("id", w.id);
    await db.from("notifs").insert({ id: crypto.randomUUID(), data: { k: "wpd", to: user, from: "support", pid, ts } });
    return;
  }
  const { data: pr } = await db.from("props").select("id,data").eq("id", pid).maybeSingle();
  if (!pr) return;
  const d = pr.data as Record<string, unknown>;
  if (kind === "pin") {
    const { data: s } = await db.from("settings").select("data").eq("id", "main").maybeSingle();
    const days = numOr((s?.data?.cfg || {}).pinDays, 7);
    const { data: pins } = await db.from("props").select("data->po").eq("data->>pin", "1");
    const mx = Math.max(0, ...((pins || []) as any[]).map((x) => Number(x.po) || 0));
    await db.from("props").update({ data: { ...d, pin: 1, po: mx + 1, pe: days ? ts + days * 864e5 : 0, pq: 0, pinRef: ref } }).eq("id", pr.id);
    await db.from("notifs").insert({ id: crypto.randomUUID(), data: { k: "pn", to: user, from: "support", pid, t: "تم تثبيت إعلانك بالواجهة", ts } });
    return;
  }
  await db.from("props").update({ data: { ...d, paid: 1, payRef: ref } }).eq("id", pr.id);
  await db.from("notifs").insert({ id: crypto.randomUUID(), data: { k: "pd", to: user, from: "support", pid, ts } });
}

async function markPaid(link: string, amount: string, paymentId: string, provider: string, live: boolean) {
  const { data: rows } = await db.from("pays").select("id,data").eq("data->>link", link).limit(1);
  const rec = rows?.[0];
  if (!rec) return "unknown_link";
  const p = rec.data as Record<string, unknown>;
  if (p.st === "مدفوع") return "already";
  if (String(p.amt) !== String(amount)) {
    await db.from("pays").update({ data: { ...p, st: "مبلغ غير مطابق", gwAmt: amount, gwId: paymentId } }).eq("id", rec.id);
    return "amount_mismatch";
  }
  // conditional update: when two deliveries race (SwiftPay sends both payment_link.paid and payment.succeeded) only one wins
  const { data: won } = await db.from("pays").update({ data: { ...p, st: "مدفوع", unv: 0, gwId: paymentId, provider, live, paidAt: Date.now() } })
    .eq("id", rec.id).eq("data->>st", String(p.st)).select("id");
  if (!won?.length) return "already";
  if (p.pid || p.kind === "topup") await fulfil(String(p.kind || "pub"), String(p.pid), String(p.user), rec.id, String(p.tbl || "p"), Number(p.plan) || 0);
  if (p.vref) await db.rpc("vid_confirm", { p_ref: String(p.vref) });
  return "paid";
}

// Ask SwiftPay directly whether a link was paid (used on return and for webhooks that can't be signature-checked).
// The payload of an unsigned webhook is never trusted: it only triggers this server-to-server check.
async function verifyLink(link: string) {
  if (!KEY || !link) return "no_key";
  const r = await fetch(`${BASE}/payment-links/${encodeURIComponent(link)}`, { headers: { Authorization: `Bearer ${KEY}` }, signal: AbortSignal.timeout(15000) });
  const j = await r.json().catch(() => ({})) as Record<string, unknown>;
  const d = (j.data && typeof j.data === "object" ? j.data : j) as Record<string, any>;
  const pays: any[] = Array.isArray(d.payments) ? d.payments : [];
  const ok = pays.find((p) => String(p?.status || "").toUpperCase() === "SUCCEEDED");
  const st = String(d.status || "").toUpperCase();
  const paid = !!ok || !!d.paidAt || ["PAID", "COMPLETED", "SUCCEEDED", "USED"].includes(st) || Number(d.paymentsCount || d.paidCount || d.timesPaid || 0) > 0;
  console.log(JSON.stringify({ swiftpay_verify: link, http: r.status, status: d.status ?? null, keys: Object.keys(d).slice(0, 40), pays: pays.length, paid }));
  if (!r.ok || !paid) return "not_paid";
  return await markPaid(link, String(ok?.amount ?? d.amount ?? ""), String(ok?.id || ok?.paymentId || ""), String(ok?.provider || ""), !!d.isLive);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const url = new URL(req.url);

  // ---------- webhook from SwiftPayIQ
  if (url.searchParams.get("hook") === "1") {
    const raw = await req.text();
    if (!WHSEC) { // no signing secret stored: re-check the link with SwiftPay instead of trusting the body
      let ev0: { event?: string; data?: Record<string, unknown> } = {};
      try { ev0 = JSON.parse(raw); } catch { return J({ error: "bad_json" }, 400); }
      const l0 = String(ev0.data?.paymentLinkId || "");
      if (!l0 || !/^[\w-]{4,80}$/.test(l0)) return J({ ok: true, ignored: ev0.event || "" });
      const { data: known } = await db.from("pays").select("id").eq("data->>link", l0).limit(1);
      if (!known?.length) return J({ ok: true, ignored: "unknown_link" });
      return J({ ok: true, result: await verifyLink(l0) });
    }
    const sig = req.headers.get("x-swiftpay-signature") || "";
    const parts = Object.fromEntries(sig.split(",").map((x) => x.trim().split("=", 2)));
    const t = Number(parts.t), v1 = String(parts.v1 || "");
    if (!t || !v1 || Math.abs(Date.now() / 1000 - t) > 300) return J({ error: "bad_signature" }, 401);
    if (!safeEq(await hmacHex(WHSEC, `${t}.${raw}`), v1)) return J({ error: "bad_signature" }, 401);
    let ev: { event?: string; data?: Record<string, unknown> } = {};
    try { ev = JSON.parse(raw); } catch { return J({ error: "bad_json" }, 400); }
    const d = ev.data || {};
    console.log(JSON.stringify({ swiftpay_event: ev.event, link: d.paymentLinkId || null, status: d.status || null, live: d.isLive ?? null }));
    if ((ev.event === "payment_link.paid" || ev.event === "payment.succeeded") && d.paymentLinkId && String(d.status || "SUCCEEDED") === "SUCCEEDED") {
      const r = await markPaid(String(d.paymentLinkId), String(d.amount ?? ""), String(d.paymentId || ""), String(d.provider || ""), !!d.isLive);
      return J({ ok: true, result: r });
    }
    return J({ ok: true, ignored: ev.event || "" });
  }

  let body: Record<string, unknown> = {};
  try { body = await req.json(); } catch { /* empty */ }
  if (body.action === "ready") return J({ ready: !!KEY, signed: !!WHSEC, test: KEY.startsWith("spi_test_") });
  const tok = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  const { data: au } = await db.auth.getUser(tok);
  if (!au?.user) return J({ error: "auth" }, 401);
  const { data: pf } = await db.from("profiles").select("phone,data").eq("id", au.user.id).maybeSingle();
  if (!pf || ji((pf.data as Record<string, unknown>)?.ban)) return J({ error: "auth" }, 401);
  const user = String(pf.phone);

  try {
    if (body.action === "init") {
      if (!KEY) return J({ error: "not_configured" }, 503);
      const pid = String(body.pid || "");
      const kind = ["pin", "want", "promo", "renew", "topup"].includes(String(body.kind)) ? String(body.kind) : "pub";
      const tbl = ["m", "c"].includes(String(body.tbl)) ? String(body.tbl) : "p";
      const plan = kind === "topup" ? Math.round(Number(body.pack) || 0) : [5, 10, 30].includes(Number(body.plan)) ? Number(body.plan) : 0;
      let label = "";
      if (kind === "promo" && !plan) return J({ error: "bad_plan" }, 400);
      if (kind === "topup") {
        if (!plan) return J({ error: "bad_pack" }, 400);
        label = `إيجاري · شحن رصيد ${plan}`;
        const { data: cur } = await db.from("wallets").select("bal").eq("phone", user).maybeSingle();
        const { data: sc } = await db.from("settings").select("data").eq("id", "main").maybeSingle();
        const wc = ((sc?.data as any)?.cfg || {}) as Record<string, unknown>;
        const wmax = numOr(wc.walletMax, 500000), wcap = numOr(wc.walletDayCap, 200000);
        if ((Number(cur?.bal) || 0) + plan > wmax) return J({ error: "wallet_max", max: wmax }, 409);
        const { data: tx } = await db.from("wallet_tx").select("delta").eq("phone", user).eq("kind", "topup").gt("ts", Date.now() - 864e5);
        if ((tx || []).reduce((a: number, x: any) => a + Number(x.delta), 0) + plan > wcap) return J({ error: "wallet_daycap", cap: wcap }, 409);
      } else if (kind === "promo" || kind === "renew") {
        const table = tbl === "m" ? "market" : tbl === "c" ? "cars" : "props";
        const { data: it } = await db.from(table).select("id,data").eq("id", pid).maybeSingle();
        const idt = (it?.data || {}) as Record<string, unknown>;
        if (!it || (idt.owner ?? idt.u) !== user) return J({ error: "not_found" }, 404);
        if (kind === "promo") {
          const live = table === "props" ? ji(idt.ok) && !ji(idt.pd) : idt.st === "a" && Number(idt.ex) > Date.now();
          if (!live) return J({ error: "not_live" }, 409);
          if (Number(idt.bs) > Date.now()) return J({ error: "already_boosted" }, 409);
          label = `إيجاري · ترويج إعلان ${plan} يوم #${pid.slice(-6)}`;
        } else label = `إيجاري · تجديد إعلان 25 يوم #${pid.slice(-6)}`;
      } else if (kind === "want") {
        const { data: w } = await db.from("wants").select("id,data").eq("id", pid).maybeSingle();
        const wd = (w?.data || {}) as Record<string, unknown>;
        if (!w || wd.u !== user) return J({ error: "not_found" }, 404);
        if (ji(wd.paid)) return J({ error: "already_paid" }, 409);
        label = `إيجاري · نشر طلب سكن #${pid.slice(-6)}`;
      } else {
        const { data: pr } = await db.from("props").select("id,data").eq("id", pid).maybeSingle();
        const pd = (pr?.data || {}) as Record<string, unknown>;
        if (!pr || pd.owner !== user) return J({ error: "not_found" }, 404);
        if (kind === "pub" && ji(pd.paid)) return J({ error: "already_paid" }, 409);
        if (kind === "pin" && (!ji(pd.ok) || ji(pd.pd))) return J({ error: "not_live" }, 409);
        if (kind === "pin" && ji(pd.pin) && (!Number(pd.pe) || Number(pd.pe) > Date.now())) return J({ error: "already_paid" }, 409);
        label = kind === "pin" ? `إيجاري · تثبيت إعلان #${pid.slice(-6)}` : `إيجاري · نشر إعلان #${pid.slice(-6)}`;
      }
      const { count: recent } = await db.from("pays").select("id", { count: "exact", head: true })
        .eq("data->>user", user).gt("data->>ts", String(Date.now() - 3600e3));
      if ((recent || 0) >= 6) return J({ error: "rate" }, 429);
      // video discount code (EJV-XXXXXX): issued by vid_claim, valid 24h, single use. Reserved now, confirmed when the payment is fulfilled.
      const rawPromo = String(body.promo || "").trim(), vcode = String(body.vcode || (/^EJV-/i.test(rawPromo) ? rawPromo : "")).trim().toUpperCase();
      let amount = await priceFor(kind, kind === "pub" && !/^EJV-/i.test(rawPromo) ? rawPromo : "", plan);
      let vref = "";
      if (vcode && kind !== "topup" && amount > 0) {
        if (!/^EJV-[A-Z0-9]{6}$/.test(vcode)) return J({ error: "bad_code" }, 400);
        const vr = `${kind}:${pid}:${plan}`;
        const { data: rv } = await db.rpc("vid_reserve", { p_code: vcode, p_phone: user, p_ref: vr });
        if (!rv?.ok) return J({ error: "bad_code" }, 400);
        amount = Math.max(1, Math.round(amount * (100 - Number(rv.pct)) / 100));
        vref = vr;
      }
      if (amount <= 0) {
        if (kind === "renew") { await fulfilItem(kind, tbl, pid, user, "free", 0); return J({ free: 1 }); }
        return J({ error: "free" }, 400);
      }
      if (ji(body.wallet) && kind !== "topup") { // pay from the in-app balance instead of the gateway
        const wref = "WL" + Date.now() + Math.random().toString(36).slice(2, 6);
        const rec = { ref: wref, user, amt: amount, gateway: "wallet", kind, pid, tbl, plan, vref, st: "مدفوع", unv: 0, at: new Date().toISOString().slice(0, 10), ts: Date.now(), paidAt: Date.now() };
        await db.from("pays").insert({ id: wref, data: rec });
        const { data: mv } = await db.rpc("wallet_move", { p_phone: user, p_delta: -amount, p_kind: "spend", p_ref: wref, p_note: label.slice(0, 100) });
        if (!mv?.ok) {
          await db.from("pays").delete().eq("id", wref);
          return J({ error: mv?.err === "funds" ? "funds" : "wallet_failed", bal: mv?.bal ?? null }, mv?.err === "funds" ? 402 : 500);
        }
        try { await fulfil(kind, pid, user, wref, tbl, plan); }
        catch (e) {
          await db.rpc("wallet_move", { p_phone: user, p_delta: amount, p_kind: "refund", p_ref: wref, p_note: "استرجاع: فشل التنفيذ" });
          await db.from("pays").update({ data: { ...rec, st: "فشل وتم الاسترجاع" } }).eq("id", wref);
          return J({ error: "server" }, 500);
        }
        if (vref) await db.rpc("vid_confirm", { p_ref: vref });
        return J({ wallet: 1, paid: 1, ref: wref, amount, bal: mv.bal });
      }
      // reuse an open link for the same listing instead of creating a new one each tap
      const { data: open } = await db.from("pays").select("id,data").eq("data->>pid", pid).eq("data->>kind", kind).eq("data->>plan", String(plan)).eq("data->>st", "بالانتظار").gt("data->>ts", String(Date.now() - 3600e3 * 1.5)).limit(1);
      if (open?.[0] && String((open[0].data as Record<string, unknown>).amt) === String(amount) && (open[0].data as Record<string, unknown>).url) {
        const o = open[0].data as Record<string, unknown>;
        return J({ url: o.url, ref: open[0].id, amount });
      }
      const payload: Record<string, unknown> = {
        title: label,
        amount: String(amount),
        isReusable: false,
        expiresAt: new Date(Date.now() + 2 * 3600e3).toISOString(),
        customerName: String((pf.data as Record<string, unknown>)?.name || "").slice(0, 60) || "عميل إيجاري",
        customerPhone: "+964" + user.slice(1),
        returnUrl: RETURN_URL,
      };
      const create = () => fetch(`${BASE}/payment-links`, {
        method: "POST", headers: { Authorization: `Bearer ${KEY}`, "Content-Type": "application/json" }, body: JSON.stringify(payload), signal: AbortSignal.timeout(15000),
      });
      let r = await create();
      if (r.status === 400) { // older API without returnUrl: retry without it (dashboard redirects still apply)
        const t = await r.text();
        if (/returnUrl/i.test(t)) { delete payload.returnUrl; r = await create(); }
        else r = new Response(t, { status: 400 });
      }
      const j = await r.json().catch(() => ({})) as Record<string, unknown>;
      const link = (j.data && typeof j.data === "object" ? j.data : j) as Record<string, unknown>;
      const payUrl = String(link.payPageUrl || "");
      if (!r.ok || !link.id || !payUrl) {
        console.log(JSON.stringify({ swiftpay_init_failed: r.status, body: JSON.stringify(j).slice(0, 300) }));
        return J({ error: "gateway_failed" }, 502);
      }
      const ref = "SP" + Date.now() + Math.random().toString(36).slice(2, 6);
      await db.from("pays").insert({
        id: ref,
        data: { ref, user, amt: amount, gateway: "swiftpay", kind, pid, tbl, plan, vref, link: String(link.id), url: payUrl, st: "بالانتظار", unv: 1,
          at: new Date().toISOString().slice(0, 10), ts: Date.now() },
      });
      return J({ url: payUrl, ref, amount });
    }

    if (body.action === "status") {
      const ref = String(body.ref || "");
      const { data: rec } = await db.from("pays").select("data").eq("id", ref).maybeSingle();
      const p = (rec?.data || {}) as Record<string, unknown>;
      if (!rec || p.user !== user) return J({ error: "not_found" }, 404);
      if (p.st === "بالانتظار" && p.link) {
        await verifyLink(String(p.link));
        const { data: r2 } = await db.from("pays").select("data").eq("id", ref).maybeSingle();
        const p2 = (r2?.data || p) as Record<string, unknown>;
        return J({ ref, st: p2.st, paid: p2.st === "مدفوع", pid: p2.pid || null, kind: p2.kind || "pub" });
      }
      return J({ ref, st: p.st, paid: p.st === "مدفوع", pid: p.pid || null, kind: p.kind || "pub" });
    }

    return J({ error: "unknown_action" }, 400);
  } catch (e) {
    return J({ error: "server" }, 500);
  }
});
