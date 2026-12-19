// AJERLI web push: called by database triggers (x-hook secret) and, with GET, gives the public VAPID key.
import { createClient } from "jsr:@supabase/supabase-js@2";
import * as webpush from "jsr:@negrel/webpush@0.5.0";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "content-type, authorization, apikey, x-client-info" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...CORS, "Content-Type": "application/json" } });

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

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  try {
    if (req.method === "GET") { await server(); return json({ key: PUB }); }
    const { data: h, error: hookError } = await db.from("push_kv").select("v").eq("k", "hook").single();
    if (hookError) throw hookError;
    if (!h?.v || req.headers.get("x-hook") !== h.v) return json({ error: "forbidden" }, 403);
    const p = await req.json();
    const k = String(p.k || "");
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
