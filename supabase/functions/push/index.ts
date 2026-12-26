// AJERLI web push: called by database triggers (x-hook secret) and, with GET, gives the public VAPID key.
import { createClient } from "jsr:@supabase/supabase-js@2";
import * as webpush from "jsr:@negrel/webpush@0.5.0";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "content-type, authorization, apikey, x-client-info" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...CORS, "Content-Type": "application/json" } });

// Flutter app tokens are saved as endpoint FCM_EP + token; they go through FCM HTTP v1 with the
// service account JSON in the FCM_SA secret. Without the secret those rows are skipped.
const FCM_EP = "https://fcm.googleapis.com/v1/token/";
let FCM: { tok: string; exp: number; pid: string } | null = null;
const b64u = (b: ArrayBuffer | string) => btoa(typeof b === "string" ? b : String.fromCharCode(...new Uint8Array(b))).replace(/=+$/, "").replace(/\+/g, "-").replace(/\//g, "_");
async function fcmAuth() {
  if (FCM && FCM.exp > Date.now() + 60000) return FCM;
  const raw = Deno.env.get("FCM_SA");
  if (!raw) return null;
  let sa: any;
  try { sa = JSON.parse(raw.trim()); } catch {
    // Pasting the file can turn the key's "\\n" escapes into real line breaks or curly quotes: read the three fields directly.
    const t = raw.replace(/[\u201c\u201d]/g, '"');
    const f = (k: string) => (t.match(new RegExp('"' + k + '"\\s*:\\s*"([\\s\\S]*?)"\\s*[,}]')) || [])[1];
    sa = { project_id: f("project_id"), client_email: f("client_email"), private_key: (f("private_key") || "").replace(/\\n/g, "\n") };
    if (!sa.private_key) throw new Error("FCM_SA is not valid JSON (length " + raw.length + ", starts " + JSON.stringify(t.trim().slice(0, 2)) + ")");
  }
  if (!sa.private_key || !sa.client_email || !sa.project_id) throw new Error("FCM_SA is missing private_key/client_email/project_id");
  const now = Math.floor(Date.now() / 1000);
  const head = b64u(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = b64u(JSON.stringify({ iss: sa.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging", aud: "https://oauth2.googleapis.com/token", iat: now, exp: now + 3600 }));
  const der = Uint8Array.from(atob(String(sa.private_key).replace(/-----[^-]+-----|\s/g, "")), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = b64u(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(head + "." + claim)));
  const r = await fetch("https://oauth2.googleapis.com/token", { method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" }, body: "grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=" + head + "." + claim + "." + sig });
  const j = await r.json();
  if (!j.access_token) throw new Error("google token: " + r.status + " " + (j.error || "") + " " + (j.error_description || ""));
  FCM = { tok: j.access_token, exp: Date.now() + (j.expires_in || 3600) * 1000, pid: sa.project_id };
  return FCM;
}
// true: sent; false: token gone (row should be dropped); null: not sent.
async function fcmSend(token: string, m: { title: string; body: string; url: string; tag: string }) {
  const a = await fcmAuth();
  if (!a) return null;
  const r = await fetch(`https://fcm.googleapis.com/v1/projects/${a.pid}/messages:send`, {
    method: "POST", headers: { authorization: "Bearer " + a.tok, "content-type": "application/json" },
    body: JSON.stringify({ message: { token, notification: { title: m.title, body: m.body }, data: { url: m.url }, android: { ttl: "86400s", collapse_key: m.tag.slice(0, 60), notification: { tag: m.tag.slice(0, 60), color: "#F5B800" } } } }),
  });
  if (r.ok) return true;
  console.error("fcm send " + r.status + " " + (await r.text()).slice(0, 300));
  return r.status === 404 ? false : null;
}

let SERVER: webpush.ApplicationServer | null = null, PUB = "";
async function server() {
  if (SERVER) return SERVER;
  const { data } = await db.from("push_kv").select("v").eq("k", "vapid").maybeSingle();
  let keys: CryptoKeyPair;
  if (data?.v) keys = await webpush.importVapidKeys(data.v as webpush.ExportedVapidKeys, { extractable: true });
  else {
    keys = await webpush.generateVapidKeys({ extractable: true });
    const ex = await webpush.exportVapidKeys(keys);
    const { error } = await db.from("push_kv").insert({ k: "vapid", v: ex });
    if (error) { // another instance created it first: use theirs
      const r = await db.from("push_kv").select("v").eq("k", "vapid").single();
      keys = await webpush.importVapidKeys(r.data!.v as webpush.ExportedVapidKeys, { extractable: true });
    }
  }
  PUB = await webpush.exportApplicationServerKey(keys);
  SERVER = await webpush.ApplicationServer.new({ contactInformation: "mailto:support@ejari-iq.pages.dev", vapidKeys: keys });
  return SERVER;
}

const TITLE: Record<string, string> = {
  a: "✅ تمت الموافقة على إعلانك", x: "❌ إعلانك يحتاج تعديل", s: "💬 رد من خدمة العملاء", m: "💬 رسالة جديدة", lnc: "💬 رسالة جديدة عن خط",
  l: "❤️ أحد أعجبه إعلانك", f: "👤 متابع جديد", n: "🏠 إعلان جديد ممن تتابعهم",
  msg: "💬 رسالة دعم جديدة", pend: "🕒 إعلان ينتظر المراجعة", rep: "🚩 بلاغ جديد على إعلان", ann: "📣 اجرلي", ss: "🔔 إعلان جديد يطابق بحثك",
  wm: "🔎 مستأجر يدوّر على شي مثل عقارك", wa: "✅ نشرنا طلب السكن مالتك", wx: "❌ طلب السكن يحتاج تعديل", wpend: "🕒 طلب سكن ينتظر المراجعة", wc: "💬 رسالة على طلب السكن", wr: "🏠 اكو نتائج مقاربة لطلبك", pd: "💳 وصلت دفعتك، إعلانك بالمراجعة", wpd: "💳 وصلت دفعة طلب السكن", wt: "💰 تم شحن رصيدك", rn: "🔄 تم تجديد إعلانك", bp: "🚀 تم تفعيل ترويج إعلانك", xd: "⚠️ إعلانك راح ينحذف قريباً", pn: "📌 تم تثبيت إعلانك", ca: "🚗 سيارة جديدة تطابق طلبك", ja: "💼 متقدم جديد على وظيفتك",
  ap: "👨‍👩‍👧 طلب جديد على عقارك", as: "📩 ردّ المؤجر على طلبك", sv: "🛠️ تحديث طلب الصيانة", svn: "🛠️ طلب صيانة جديد",
  dr: "📉 نزل سعر عقار بمفضلتك", wk: "🏠 ملخص الأسبوع من اجرلي", svo: "🛠️ طلب خدمة قريب منك", svt: "✅ قبل الفني طلبك", svd: "✔️ تم إنجاز طلبك", svm: "💬 رسالة من الفني", svmt: "💬 رسالة من الزبون",
  dlo: "🛵 طلب توصيل جديد", dls: "🛵 تحديث طلب التوصيل", m24h: "📍 مكانك انخفى مؤقتاً", lnq: "🚗 طلب رقم جديد", lna: "🚗 رد على طلب رقمك",
  lnr: "🚌 مراجعة إعلان الخط", tkr: "🛠️ مراجعة حسابك كفني", dpr: "🛵 مراجعة حساب التوصيل", m2r: "🕐 مراجعة مكانك (24 ساعة)", jh: "⚠️ الإدارة أخفت وظيفتك", rt: "⭐ تقييم جديد على عقارك",
};
const BODY: Record<string, string> = {
  a: "صار إعلانك منشور ويشوفه الكل", m: "افتح التطبيق حتى تشوف الرسالة", l: "افتح التطبيق للتفاصيل", f: "افتح التطبيق للتفاصيل", n: "افتح التطبيق حتى تشوفه",
};
const REVIEWED = ["lnr", "tkr", "dpr", "m2r"];

async function names(phones: string[]) {
  if (!phones.length) return {} as Record<string, string>;
  const { data } = await db.from("profiles").select("phone,data").in("phone", phones);
  return Object.fromEntries((data || []).map((r: any) => [r.phone, r.data?.name || ""]));
}

// iPhone (App Store build) tokens are saved as endpoint APNS_EP + token and go straight to Apple.
// Secrets: APNS_KEY (the .p8 text), APNS_KEY_ID, APNS_TEAM_ID. Without them those rows are skipped.
const APNS_EP = "https://api.push.apple.com/3/device/", APNS_TOPIC = "iq.ejari.app";
let APNS: { tok: string; at: number } | null = null;
async function apnsAuth() {
  if (APNS && Date.now() - APNS.at < 45 * 60000) return APNS.tok; // Apple wants a token reused for 20 to 60 minutes
  const pem = Deno.env.get("APNS_KEY"), kid = Deno.env.get("APNS_KEY_ID"), iss = Deno.env.get("APNS_TEAM_ID");
  if (!pem || !kid || !iss) return null;
  const der = Uint8Array.from(atob(pem.replace(/\\n/g, "").replace(/-----[^-]+-----|\s/g, "")), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const head = b64u(JSON.stringify({ alg: "ES256", kid: kid.trim() })) + "." + b64u(JSON.stringify({ iss: iss.trim(), iat: Math.floor(Date.now() / 1000) }));
  const sig = b64u(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(head)));
  APNS = { tok: head + "." + sig, at: Date.now() };
  return APNS.tok;
}
// true: sent; false: token gone (row should be dropped); null: not sent.
async function apnsSend(token: string, m: { title: string; body: string; url: string; tag: string }) {
  if (!/^[0-9a-f]{64,200}$/i.test(token)) return false;
  const a = await apnsAuth();
  if (!a) return null;
  const r = await fetch(APNS_EP + token, {
    method: "POST",
    headers: { authorization: "bearer " + a, "apns-topic": APNS_TOPIC, "apns-push-type": "alert", "apns-priority": "10", "apns-expiration": String(Math.floor(Date.now() / 1000) + 86400), "apns-collapse-id": m.tag.replace(/[^\w-]/g, "").slice(0, 60) || "ajarli", "content-type": "application/json" },
    body: JSON.stringify({ aps: { alert: { title: m.title, body: m.body }, sound: "default" }, url: m.url }),
  });
  if (r.ok) return true;
  const why = (await r.text()).slice(0, 200);
  console.error("apns send " + r.status + " " + why);
  if (r.status === 403) APNS = null;
  return r.status === 410 || /BadDeviceToken|DeviceTokenNotForTopic/.test(why) ? false : null;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  try {
    if (req.method === "GET") { await server(); return json({ key: PUB }); }
    const { data: h, error: hookError } = await db.from("push_kv").select("v").eq("k", "hook").single();
    if (hookError) throw hookError;
    if (!h?.v || req.headers.get("x-hook") !== h.v) return json({ error: "forbidden" }, 403);
    const p = await req.json();
    const k = String(p.k || "");
    // nothing is sent to someone who blocked the sender
    if (p.to && p.from && p.from !== "support") {
      const { data: bl } = await db.from("blocks").select("phone").eq("phone", String(p.to)).eq("blocked", String(p.from)).maybeSingle();
      if (bl) return json({ sent: 0 });
    }
    // who receives it
    let q = db.from("push_subs").select("id,phone,sub");
    if (p.all) { /* everyone */ }
    else if (p.staff) {
      const { data: st, error: staffError } = await db.from("profiles").select("phone").in("data->>role", ["admin", "cs"]);
      if (staffError) throw staffError;
      const ph = (st || []).map((r: any) => r.phone).filter(Boolean);
      if (!ph.length) return json({ sent: 0 });
      q = q.in("phone", ph);
    } else if (p.to) q = q.eq("phone", String(p.to));
    else return json({ sent: 0 });
    const { data: subs, error: subscriptionError } = await q;
    if (subscriptionError) throw subscriptionError;
    if (!subs?.length) return json({ sent: 0 });
    // technician offers go only to the technicians app; customer updates only to the main app
    const list = (subs as any[]).filter((r) => k === "svo" || k === "svmt" || k === "tkr" ? r.sub?.app === "tech/" : (k === "svm" || k === "svt" || k === "svd" || k === "dr" || k === "wk" || k === "dlo" || k === "dls" || k === "m24h" || k === "lnq" || k === "lna" || k === "lnr" || k === "dpr" || k === "m2r" || k === "jh" || k === "rt" || k === "lnc") ? !r.sub?.app : true);
    if (!list.length) return json({ sent: 0 });
    let body = String((k === "as" || k === "sv") ? "" : (p.t || BODY[k] || "افتح التطبيق للتفاصيل"));
    if (k === "ap") body = "افتح طلبات العائلة الخاصة حتى تشوف المتقدم";
    if (k === "as") body = "افتح التطبيق حتى تشوف الرد";
    if (k === "wm") body = "شوف الطلب واقترح عليه عقارك";
    if (k === "wa") body = "المؤجرين يكدرون يشوفون طلبك هسة";
    if (k === "wr") body = "إذا تحب تتصفحها، اضغط هنا";
    if (k === "pd") body = "إعلانك ينتظر موافقة خدمة العملاء";
    if (k === "wpd") body = "طلبك ينتظر موافقة خدمة العملاء";
    if (k === "wt") body = (Number(p.t) > 0 ? Number(p.t).toLocaleString("en") + " د.ع انضافت لرصيدك" : "انضاف المبلغ لرصيدك") + ". افتح التطبيق وشوف رصيدك";
    if (k === "rn") body = (p.t ? p.t + " · " : "") + "تجدد إعلانك 25 يوم إضافية";
    if (k === "bp") body = (p.t ? p.t + " · " : "") + "صار إعلانك مروّج ويطلع أول القائمة";
    if (k === "xd") body = (p.t ? p.t + " · " : "") + "جدّده حتى يبقى";
    if (k === "sv") body = p.t === "done" ? "تم إنجاز طلبك" : "بدأنا بتنفيذ طلبك";
    if (k === "svo") body = "يبعد عنك " + (p.t || "") + " كم. افتح التطبيق وأقبل الطلب قبل غيرك";
    if (k === "svt") body = (p.t ? "الفني " + p.t : "الفني") + " قبل طلبك وراح يتواصل ويّاك";
    if (k === "dr") body = (p.t ? "السعر صار " + p.t + " د.ع. " : "") + "افتح التطبيق وشوفه";
    if (k === "wk") body = (p.t || "") + " عقارات جديدة بمنطقتك هذا الأسبوع";
    if (k === "svm" || k === "svmt") body = p.t || "افتح التطبيق حتى تشوف الرسالة";
    if (k === "ca") body = (p.t ? p.t + " · " : "") + "افتح التطبيق وشوفها";
    if (k === "ja") body = (p.t ? p.t + " · " : "") + "افتح التطبيق وشوف المتقدمين";
    if (k === "dlo") body = (Number(p.t) > 0 ? "بقيمة " + Number(p.t).toLocaleString("en") + " د.ع. " : "") + "افتح التطبيق وأقبل الطلب";
    if (k === "dls") body = ({ acc: "المزود قبل طلبك", way: "طلبك بالطريق إلك", done: "وصل طلبك، تكدر تقيّم المزود", rej: "المزود اعتذر عن طلبك", cx: "الزبون ألغى الطلب" } as Record<string, string>)[String(p.t)] || "تغيّرت حالة طلبك";
    if (k === "m24h") body = "وصلت بلاغات إن مكانك مسكّر. الإدارة راح تراجعه، وتكدر تتواصل معهم";
    if (k === "lnc") body = (p.t ? "🚌 " + p.t + " · " : "") + "افتح الرسائل حتى تشوفها";
    if (k === "lnq") body = "كابتن يطلب رقمك لإعلانك. افتح التطبيق ووافق أو ارفض";
    if (k === "lna") body = p.t === "y" ? "وافق على طلبك، افتح الإعلان وشوف الرقم" : "اعتذر عن طلبك";
    if (REVIEWED.includes(k)) body = p.t === "y" ? "✅ تمت الموافقة، صار منشور ويشوفه الكل" : "❌ انرفض" + (p.t && p.t !== "n" ? ": " + p.t : "") + ". عدّله وأرسله مرة ثانية";
    if (k === "jh") body = (p.t ? p.t + " · " : "") + "تواصل ويّا خدمة العملاء إذا عندك استفسار";
    if (k === "svd") body = "تم إنجاز طلبك، شكراً لاستخدامك اجرلي";
    if ((k === "m" || k === "wc" || k === "f" || k === "l") && p.from) { const n = (await names([p.from]))[p.from]; if (n) body = (k === "m" || k === "wc" ? "من " + n + ": افتح التطبيق حتى تشوف الرسالة" : n + " — " + body); }
    if (k === "msg" && p.th) { const n = (await names([p.th]))[p.th]; if (n) body = n + ": " + body; }
    const title = String(p.title ? "📣 " + p.title : TITLE[k] || "اجرلي");
    const s = await server();
    let sent = 0;
    await Promise.all(list.map(async (r) => {
      const base = p.staff ? (r.sub?.app || "cs/") : (k === "svo" || k === "svmt" || k === "tkr" ? "tech/" : "");
      const url = base + (k === "s" ? "?a=chat" : k === "m" || k === "wc" || k === "lnc" ? "?a=inbox" : k === "msg" ? "?a=chat" : k === "ap" || k === "as" ? "?a=apps" : k === "sv" || k === "svt" || k === "svd" ? "?a=svc" : k === "svm" ? "?a=inbox" : k === "svmt" ? "?a=msgs" : k === "svo" ? "?a=offers" : k === "dlo" || k === "dpr" ? "?a=dlvp" : k === "dls" ? "?a=dlv" : k === "m24h" || k === "m2r" ? "?a=m24r" : k === "lnq" || k === "lnr" ? "?a=lnm" : k === "lna" ? "?a=ln" : k === "svn" ? "?a=svq" : k === "pend" || k === "rep" || k === "wpend" ? "?a=rev" : k === "wm" ? "?a=wants" : k === "wr" ? "?a=wres&w=" + p.pid : k === "wa" || k === "wx" || k === "wpd" ? "?a=wmine" : k === "pd" ? "?a=mine" : k === "wt" ? "?a=wal" : k === "ca" ? "?a=car" : k === "ja" || k === "jh" ? "?a=jobs" : k === "tkr" ? "" : k === "rn" || k === "bp" || k === "xd" || k === "pn" ? "?a=mine" : p.pid ? "?p=" + p.pid : "");
      const msg = JSON.stringify({ title, body: body.slice(0, 180), url, tag: k + (p.pid || p.th || "") });
      const ep = String(r.sub?.endpoint || ""), via = ep.startsWith(FCM_EP) ? FCM_EP : ep.startsWith(APNS_EP) ? APNS_EP : "";
      if (via) {
        try {
          const ok = await (via === FCM_EP ? fcmSend : apnsSend)(ep.slice(via.length), { title, body: body.slice(0, 180), url, tag: k + (p.pid || p.th || "") });
          if (ok) sent++;
          else if (ok === false) await db.from("push_subs").delete().eq("id", r.id);
        } catch (e) { console.error("app push delivery failed: " + (e instanceof Error ? e.message : String(e))); }
        return;
      }
      try {
        await s.subscribe({ endpoint: r.sub.endpoint, keys: r.sub.keys }).pushTextMessage(msg, { ttl: 86400 } as any);
        sent++;
      } catch (e) {
        if (e instanceof webpush.PushMessageError && e.isGone()) await db.from("push_subs").delete().eq("id", r.id);
        else console.error("push delivery failed");
      }
    }));
    return json({ sent, of: list.length });
  } catch (e) {
    console.error(e);
    return json({ error: "server" }, 500);
  }
});
