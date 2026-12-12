// EJARI accounts service: phone + password accounts on top of Supabase Auth.
// Phones are mapped to internal e-mail addresses that are never shown or mailed.
import { createClient } from "npm:@supabase/supabase-js@2";
import { deliver, DEFAULT_ORDER, type Channel, type MsgCfg, type WaCfg } from "./otp.ts";

const SB_URL = Deno.env.get("SUPABASE_URL")!;
const SRK = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
const OWNER = "07705020400";
const DOMAIN = "phone.ejari.invalid";
const PH = /^07[3-9]\d{8}$/;
const MIN_PW = 6;
// Reject the most common / trivially guessable passwords.
const COMMON = new Set(["123456","1234567","12345678","123456789","1234567890","654321","111111","000000","222222","333333","444444","555555","666666","777777","888888","999999","121212","112233","123123","123321","abc123","abcdef","qwerty","qwerty123","password","password1","passw0rd","iloveyou","admin123","letmein","welcome","monkey","111222","147258","159753","789456","456789","987654","987654321","0123456","01234567","ejari","ejari123","iraq123","baghdad"]);
const weak = (pw: string) => COMMON.has(pw.toLowerCase()) || /^(.)\1+$/.test(pw) || /^\d{6,}$/.test(pw) && "0123456789".includes(pw);

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const fail = (code: string, s = 400) => json({ error: code }, s);

const admin = createClient(SB_URL, SRK, { auth: { persistSession: false, autoRefreshToken: false } });
const email = (ph: string) => `${ph}@${DOMAIN}`;
const wrap = (pw: string) => `ej:${pw}:ej`;

type Prof = { id: string; phone: string; data: Record<string, any> };

async function byPhone(phone: string): Promise<Prof | null> {
  const { data } = await admin.from("profiles").select("id,phone,data").eq("phone", phone).maybeSingle();
  return data as Prof | null;
}
async function resolve(q: string): Promise<Prof | null> {
  q = q.trim().replace(/^[@#]/, "");
  if (!q) return null;
  if (/^07\d{9}$/.test(q)) return byPhone(q);
  if (/^\d+$/.test(q)) {
    const { data } = await admin.from("profiles").select("id,phone,data").eq("data->>uid", q).maybeSingle();
    return data as Prof | null;
  }
  const { data } = await admin.from("profiles").select("id,phone,data").eq("data->>un", q.toLowerCase()).maybeSingle();
  return data as Prof | null;
}
async function caller(req: Request): Promise<Prof | null> {
  const t = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
  if (!t) return null;
  const { data } = await admin.auth.getUser(t);
  if (!data?.user) return null;
  const { data: p } = await admin.from("profiles").select("id,phone,data").eq("id", data.user.id).maybeSingle();
  return p as Prof | null;
}
async function session(phone: string, pw: string) {
  const c = createClient(SB_URL, ANON, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await c.auth.signInWithPassword({ email: email(phone), password: wrap(pw) });
  if (error || !data.session) return null;
  return { access_token: data.session.access_token, refresh_token: data.session.refresh_token };
}
async function createAccount(phone: string, pw: string, d: { name: string; role?: string; credit?: number; inv?: string }) {
  const { data, error } = await admin.auth.admin.createUser({ email: email(phone), password: wrap(pw), email_confirm: true });
  if (error || !data.user) throw new Error(error?.message || "create_failed");
  const { data: uid } = await admin.rpc("next_uid");
  const prof: Record<string, unknown> = { phone, name: d.name, role: d.role || "user", ts: Date.now(), at: new Date().toLocaleDateString("ar-IQ"), uid: Number(uid), ban: 0, credit: d.credit || 0 };
  if (d.inv) prof.inv = d.inv;
  const { error: e2 } = await admin.from("profiles").insert({ id: data.user.id, phone, data: prof });
  if (e2) { await admin.auth.admin.deleteUser(data.user.id); throw new Error(e2.message); }
  if ((d.role || "user") === "user") { try { await welcome(phone); } catch (_) { /* welcome is best-effort */ } }
  return data.user.id;
}
// Automatic welcome from the administration, placed in the new user's support thread + a notification.
const WELCOME_DEFAULT =
  "هلا بيك بإيجاري! 🎉\nحسابك تفعّل بنجاح. تكدر هسة تتصفّح العقارات، تنشر إعلانك، وتتواصل مباشرة ويا المؤجرين.\nأي سؤال أو مساعدة، احنا بخدمتك على مدار الساعة من هنا.\n— إدارة إيجاري";
async function welcome(phone: string) {
  const { data: s } = await admin.from("settings").select("data").eq("id", "main").maybeSingle();
  const txt = String((s?.data?.cfg?.welcome ?? "")).trim() || WELCOME_DEFAULT;
  const ts = Date.now();
  await admin.from("msgs").insert({ id: crypto.randomUUID(), data: { f: "a", t: txt, ts, by: "support", th: phone } });
  await admin.from("notifs").insert({ id: crypto.randomUUID(), data: { k: "s", to: phone, from: "support", t: txt, ts } });
}
// ---------- one-time codes (OTPIQ: SMS / WhatsApp for Iraq; test mode while no key is set)
const OTPIQ_KEY = Deno.env.get("OTPIQ_API_KEY") || "";
const OTPIQ_PROVIDER = Deno.env.get("OTPIQ_PROVIDER") || "whatsapp-sms";
// MOK messaging service (msg.ejari.site): WhatsApp authentication template. Backup channel after OTPIQ.
const MSG: MsgCfg | null = Deno.env.get("MSG_API_KEY") ? { url: Deno.env.get("MSG_URL") || "https://msg.ejari.site", key: Deno.env.get("MSG_API_KEY")! } : null;
const WA: WaCfg | null = Deno.env.get("WA_TOKEN") && Deno.env.get("WA_PHONE_ID")
  ? { token: Deno.env.get("WA_TOKEN")!, phoneId: Deno.env.get("WA_PHONE_ID")!, template: Deno.env.get("WA_TEMPLATE") || "ejari_otp", lang: Deno.env.get("WA_LANG") || "ar" }
  : null;
async function sha(t: string) {
  const h = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(t));
  return [...new Uint8Array(h)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
const otpHash = (phone: string, purpose: string, code: string) => sha(`${phone}|${purpose}|${code}|${SRK.slice(-24)}`);
async function sendOtp(phone: string, purpose: string) {
  const { data: last } = await admin.from("otp").select("sent_at").eq("phone", phone).maybeSingle();
  if (last && Date.now() - new Date(last.sent_at).getTime() < 60_000) return "wait";
  const { count } = await admin.from("otp_log").select("id", { count: "exact", head: true }).eq("phone", phone).gte("at", new Date(Date.now() - 3600_000).toISOString());
  if ((count || 0) >= 5) return "too_many";
  const n = new Uint32Array(1); crypto.getRandomValues(n);
  const code = String(100000 + (n[0] % 900000));
  await admin.from("otp").upsert({ phone, purpose, hash: await otpHash(phone, purpose, code), exp: new Date(Date.now() + 10 * 60_000).toISOString(), tries: 0, sent_at: new Date().toISOString() });
  if (!OTPIQ_KEY && !WA && !MSG) {
    await admin.from("otp_test").upsert({ id: phone, data: { code, purpose, at: Date.now() } });
    await admin.from("otp_log").insert({ phone, purpose, ok: true, info: "test-mode" });
    return "test";
  }
  // OTPIQ is the main channel. A resend within 15 minutes after an OTPIQ send tries WhatsApp (MOK) first: the first code may not have arrived.
  let order: Channel[] = DEFAULT_ORDER;
  if (MSG) {
    const { data: prev } = await admin.from("otp_log").select("info").eq("phone", phone).eq("ok", true).gte("at", new Date(Date.now() - 15 * 60_000).toISOString()).order("at", { ascending: false }).limit(1).maybeSingle();
    if (prev && String(prev.info || "").startsWith("otpiq:")) order = ["msg", "otpiq", "wa"];
  }
  const r = await deliver(fetch as never, { msg: MSG, wa: WA, otpiqKey: OTPIQ_KEY, otpiqProvider: OTPIQ_PROVIDER, order }, phone, code);
  await admin.from("otp_log").insert({ phone, purpose, ok: r.ok, info: (r.via ? r.via + ": " : "") + r.info.slice(0, 380) });
  return r.ok ? "sent" : "send_failed";
}
async function checkOtp(phone: string, purpose: string, code: string) {
  const { data: o } = await admin.from("otp").select("*").eq("phone", phone).maybeSingle();
  if (!o || o.purpose !== purpose || new Date(o.exp).getTime() < Date.now() || o.tries >= 5) return false;
  if ((await otpHash(phone, purpose, String(code).trim())) !== o.hash) {
    await admin.from("otp").update({ tries: o.tries + 1 }).eq("phone", phone);
    return false;
  }
  await admin.from("otp").delete().eq("phone", phone);
  await admin.from("otp_test").delete().eq("id", phone);
  return true;
}

// ---------- sign-in throttling: 5 wrong passwords lock that account's sign-in for 15 minutes
const LOCK_N = 5, LOCK_MS = 15 * 60_000;
async function lockedFor(key: string) {
  const { data } = await admin.from("login_fail").select("until").eq("id", key).maybeSingle();
  return !!(data?.until && new Date(data.until).getTime() > Date.now());
}
async function noteFail(key: string) {
  const { data } = await admin.from("login_fail").select("n,until").eq("id", key).maybeSingle();
  const expired = !!(data?.until && new Date(data.until).getTime() <= Date.now());
  const n = (expired ? 0 : Number(data?.n || 0)) + 1;
  const lock = n >= LOCK_N;
  await admin.from("login_fail").upsert({ id: key, n: lock ? 0 : n, until: lock ? new Date(Date.now() + LOCK_MS).toISOString() : null, at: new Date().toISOString() });
}

const TS_SECRET = Deno.env.get("TURNSTILE_SECRET") || "";
async function tsOk(token: string, ip: string): Promise<boolean> {
  if (!token || token.length > 2048) return false;
  try {
    const f = new URLSearchParams({ secret: TS_SECRET, response: token });
    if (ip) f.set("remoteip", ip);
    const r = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", { method: "POST", body: f });
    const j = await r.json();
    return !!j.success;
  } catch (_) { return false; }
}

// Requests without a Turnstile token (slow or filtered networks) are tolerated, but only a few per IP per hour.
const NT_MAX = 20, NT_WIN = 3600_000, ntHits = new Map<string, number[]>();
function tokenlessAllowed(ip: string): boolean {
  const now = Date.now(), k = ip || "?";
  const a = (ntHits.get(k) || []).filter((t) => now - t < NT_WIN);
  a.push(now); ntHits.set(k, a);
  if (ntHits.size > 5000) for (const [key, v] of ntHits) if (!v.some((t) => now - t < NT_WIN)) ntHits.delete(key);
  return a.length <= NT_MAX;
}
const setData = (p: Prof, patch: Record<string, unknown>) => admin.from("profiles").update({ data: { ...p.data, ...patch } }).eq("id", p.id);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const b = await req.json().catch(() => ({}));
    const a = String(b.action || "");
    const pw = String(b.pw ?? "");

    // Cloudflare Turnstile (bot protection) on abuse-prone endpoints. Enforced only when TURNSTILE_SECRET is set.
    // Grace period (until TS_GRACE): older app versions / very slow networks send no token, so a missing token is allowed;
    // a token that IS sent must still verify. After the grace period a valid token is mandatory.
    if (TS_SECRET && (a === "otp-send" || a === "login")) {
      const tok = String(b.ts || "");
      let ok: boolean | null = null;
      const ip = req.headers.get("cf-connecting-ip") || req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() || "";
      if (tok) ok = await tsOk(tok, ip);
      else if (!tokenlessAllowed(ip)) ok = false; // no token: allow only a few per IP per hour (slow/blocked Turnstile networks)
      // audit line (no personal data): lets us confirm real clients send a valid token before the grace period ends
      console.log(JSON.stringify({ ts_audit: a, token: tok ? "yes" : "no", valid: ok }));
      if (ok === false) return fail("bot", 403);
    }

    if (a === "otp-send") {
      const phone = String(b.phone || "").trim(), purpose = b.purpose === "reset" ? "reset" : "signup";
      if (!PH.test(phone)) return fail("bad_phone");
      const ex = phone === OWNER || await byPhone(phone);
      if (purpose === "signup" && ex) return fail("exists");
      if (purpose === "reset" && (!ex || phone === OWNER)) return fail("not_found", 404);
      const st = await sendOtp(phone, purpose);
      if (st === "wait" || st === "too_many" || st === "send_failed") return fail(st, 429);
      return json({ ok: true, test: st === "test" });
    }

    if (a === "reset-otp") {
      const phone = String(b.phone || "").trim();
      const p = await byPhone(phone);
      if (!p || phone === OWNER) return fail("not_found", 404);
      if (pw.length < MIN_PW) return fail("short_pw");
      if (weak(pw)) return fail("weak_pw");
      if (!(await checkOtp(phone, "reset", String(b.code || "")))) return fail("bad_code");
      if (Number(p.data.ban) === 1) return fail("banned", 403);
      await admin.auth.admin.updateUserById(p.id, { password: wrap(pw) });
      return json({ session: await session(phone, pw) });
    }

    if (a === "signup") {
      const phone = String(b.phone || "").trim(), name = String(b.name || "").trim().slice(0, 40);
      if (!PH.test(phone)) return fail("bad_phone");
      if (pw.length < MIN_PW) return fail("short_pw");
      if (weak(pw)) return fail("weak_pw");
      if (!name) return fail("no_name");
      if (phone === OWNER || await byPhone(phone)) return fail("exists");
      if (!(await checkOtp(phone, "signup", String(b.code || "")))) return fail("bad_code");
      let inv: string | undefined;
      const code = String(b.inv || "").trim().toUpperCase();
      if (code.startsWith("EJ")) {
        const ip = await resolve(code.slice(2));
        if (ip) { inv = ip.phone; }
      }
      await createAccount(phone, pw, { name, inv });
      if (inv) { const { error: ie } = await admin.rpc("invite_reward", { p_inviter: inv, p_invitee: phone }); if (ie) console.log(JSON.stringify({ invite_reward_failed: ie.message })); }
      return json({ session: await session(phone, pw) });
    }

    if (a === "bootstrap") {
      // one-time creation of the owner account; does nothing once an admin exists
      const { count } = await admin.from("profiles").select("id", { count: "exact", head: true }).eq("data->>role", "admin");
      if ((count || 0) > 0 || await byPhone(OWNER)) return fail("done", 409);
      if (pw.length < MIN_PW) return fail("short_pw");
      await createAccount(OWNER, pw, { name: "المدير", role: "admin" });
      return json({ ok: true });
    }

    if (a === "login") {
      const p = await resolve(String(b.id || ""));
      if (!p) return fail("bad_login", 401);
      if (await lockedFor(p.phone)) return fail("locked", 429);
      if (Number(p.data.ban) === 1) return fail("banned", 403);
      const role = p.data.role;
      if (b.app === "admin" && (p.phone !== OWNER || role !== "admin")) return fail("bad_login", 401);
      if (b.app === "cs" && !["admin", "cs"].includes(role)) return fail("bad_login", 401);
      const s = await session(p.phone, pw);
      if (!s) { await noteFail(p.phone); return fail("bad_login", 401); }
      await admin.from("login_fail").delete().eq("id", p.phone);
      return json({ session: s });
    }

    const me = await caller(req);
    if (!me) return fail("auth", 401);
    if (Number(me.data.ban) === 1) return fail("banned", 403);
    const role = me.data.role, staff = role === "admin" || role === "cs", isAdmin = role === "admin";

    if (a === "verify-pw") {
      // re-authentication before signing a contract; shares the sign-in lockout
      if (await lockedFor(me.phone)) return fail("locked", 429);
      if (!(await session(me.phone, pw))) { await noteFail(me.phone); return fail("bad_old"); }
      await admin.from("login_fail").delete().eq("id", me.phone);
      return json({ ok: true });
    }
    if (a === "change-pw") {
      if (pw.length < MIN_PW) return fail("short_pw");
      if (weak(pw)) return fail("weak_pw");
      // the current password is always required (a stolen session alone must not be able to take the account)
      if (b.old === undefined || String(b.old) === "") return fail("bad_old");
      if (await lockedFor(me.phone)) return fail("locked", 429);
      if (!(await session(me.phone, String(b.old)))) { await noteFail(me.phone); return fail("bad_old"); }
      await admin.from("login_fail").delete().eq("id", me.phone);
      await admin.auth.admin.updateUserById(me.id, { password: wrap(pw) });
      return json({ ok: true });
    }
    if (a === "change-phone" || a === "move") {
      const target = a === "move" ? await byPhone(String(b.old || "")) : me;
      const n = String(b.phone || "").trim();
      if (!target) return fail("not_found", 404);
      if (a === "move" && (!staff || (target.data.role === "admin" && !isAdmin))) return fail("forbidden", 403);
      if (target.phone === OWNER) return fail("forbidden", 403);
      if (a === "change-phone") {
        // changing your own number needs your current password
        if (await lockedFor(me.phone)) return fail("locked", 429);
        if (!(await session(me.phone, pw))) { await noteFail(me.phone); return fail("bad_old"); }
        await admin.from("login_fail").delete().eq("id", me.phone);
      }
      if (!PH.test(n)) return fail("bad_phone");
      if (n === OWNER || await byPhone(n)) return fail("exists");
      const { error } = await admin.auth.admin.updateUserById(target.id, { email: email(n), email_confirm: true });
      if (error) throw new Error(error.message);
      await admin.rpc("migrate_phone", { o: target.phone, n });
      return json({ ok: true, phone: n });
    }
    if (a === "delete-me") {
      if (me.phone === OWNER) return fail("forbidden", 403);
      await admin.rpc("purge_phone", { o: me.phone });
      await admin.auth.admin.deleteUser(me.id);
      return json({ ok: true });
    }
    if (a === "reset-pw") {
      if (!staff) return fail("forbidden", 403);
      const t = await byPhone(String(b.phone || ""));
      if (!t) return fail("not_found", 404);
      if (t.phone === OWNER || (t.data.role === "admin" && !isAdmin)) return fail("forbidden", 403);
      if (pw.length < MIN_PW) return fail("short_pw");
      await admin.auth.admin.updateUserById(t.id, { password: wrap(pw) });
      return json({ ok: true });
    }
    if (a === "staff-create") {
      if (!isAdmin) return fail("forbidden", 403);
      const phone = String(b.phone || "").trim(), name = String(b.name || "").trim().slice(0, 40);
      if (!PH.test(phone)) return fail("bad_phone");
      if (pw.length < MIN_PW) return fail("short_pw");
      if (phone === OWNER) return fail("forbidden", 403);
      const ex = await byPhone(phone);
      if (ex) {
        if (ex.data.role === "admin") return fail("forbidden", 403);
        await admin.auth.admin.updateUserById(ex.id, { password: wrap(pw) });
        await setData(ex, { role: "cs", ...(name ? { name } : {}) });
      } else await createAccount(phone, pw, { name: name || "موظف", role: "cs" });
      return json({ ok: true });
    }
    if (a === "staff-remove") {
      if (!isAdmin) return fail("forbidden", 403);
      const t = await byPhone(String(b.phone || ""));
      if (!t || t.data.role !== "cs") return fail("not_found", 404);
      await setData(t, { role: "user" });
      return json({ ok: true });
    }
    if (a === "review-create") {
      // Google Play review account: a normal user (no staff rights) that signs in with phone + password, no OTP.
      // The admin types the password in the admin app; it is never stored here in plain text.
      if (!isAdmin) return fail("forbidden", 403);
      const phone = String(b.phone || "").trim();
      if (!PH.test(phone)) return fail("bad_phone");
      if (pw.length < 8) return fail("short_pw");
      if (weak(pw)) return fail("weak_pw");
      if (phone === OWNER) return fail("forbidden", 403);
      let ex = await byPhone(phone);
      if (ex && Number(ex.data.rv) !== 1) return fail("exists");
      if (ex) await admin.auth.admin.updateUserById(ex.id, { password: wrap(pw) });
      else { await createAccount(phone, pw, { name: "Google Play Review" }); ex = await byPhone(phone); }
      if (ex) await setData(ex, { rv: 1, ea: 1, ban: 0 });
      return json({ ok: true });
    }
    return fail("unknown_action");
  } catch (e) {
    return json({ error: String((e as Error)?.message || e) }, 500);
  }
});
