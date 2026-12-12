// One-time-code delivery over OTPIQ, the MOK messaging service (msg.ejari.site, WhatsApp authentication template)
// and WhatsApp Cloud API directly. Default order: OTPIQ first, the others as backups.
// Pure functions: the caller passes fetch, so tests need no network.
export type Fetch = (url: string, init: { method: string; headers: Record<string, string>; body: string }) => Promise<{ ok: boolean; status: number; text(): Promise<string> }>;
export type WaCfg = { token: string; phoneId: string; template: string; lang: string };
export type MsgCfg = { url: string; key: string };

// Iraqi local number 07xxxxxxxxx -> international digits 9647xxxxxxxxx
export const intl = (phone: string) => "964" + phone.slice(1);

// Meta authentication templates take the code in the body and again in the copy-code button.
export function waPayload(phone: string, code: string, cfg: WaCfg) {
  return {
    messaging_product: "whatsapp",
    to: intl(phone),
    type: "template",
    template: {
      name: cfg.template,
      language: { code: cfg.lang },
      components: [
        { type: "body", parameters: [{ type: "text", text: code }] },
        { type: "button", sub_type: "url", index: "0", parameters: [{ type: "text", text: code }] },
      ],
    },
  };
}

export async function sendWhatsApp(f: Fetch, cfg: WaCfg, phone: string, code: string) {
  const r = await f(`https://graph.facebook.com/v21.0/${encodeURIComponent(cfg.phoneId)}/messages`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${cfg.token}` },
    body: JSON.stringify(waPayload(phone, code, cfg)),
  });
  return { ok: r.ok, info: `wa ${r.status} ${(await r.text()).slice(0, 300)}` };
}

// The messaging service sends the code we generated; Ejari still checks the code itself.
export async function sendMsg(f: Fetch, cfg: MsgCfg, phone: string, code: string) {
  const r = await f(`${cfg.url.replace(/\/+$/, "")}/v1/otp/deliver`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${cfg.key}` },
    body: JSON.stringify({ phone, code }),
  });
  return { ok: r.ok, info: `msg ${r.status} ${(await r.text()).slice(0, 300)}` };
}

export async function sendOtpiq(f: Fetch, key: string, provider: string, phone: string, code: string) {
  const r = await f("https://api.otpiq.com/api/sms", {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${key}` },
    body: JSON.stringify({ phoneNumber: intl(phone), smsType: "verification", verificationCode: code, provider }),
  });
  return { ok: r.ok, info: `otpiq ${r.status} ${(await r.text()).slice(0, 300)}` };
}

export type Channel = "otpiq" | "msg" | "wa";
export const DEFAULT_ORDER: Channel[] = ["otpiq", "msg", "wa"];

// Tries each configured channel in order; the first that accepts the message wins.
export async function deliver(f: Fetch, o: { msg?: MsgCfg | null; wa?: WaCfg | null; otpiqKey?: string; otpiqProvider?: string; order?: Channel[] }, phone: string, code: string) {
  const notes: string[] = [];
  const send: Record<Channel, (() => Promise<{ ok: boolean; info: string }>) | null> = {
    otpiq: o.otpiqKey ? () => sendOtpiq(f, o.otpiqKey!, o.otpiqProvider || "whatsapp-sms", phone, code) : null,
    msg: o.msg ? () => sendMsg(f, o.msg!, phone, code) : null,
    wa: o.wa ? () => sendWhatsApp(f, o.wa!, phone, code) : null,
  };
  for (const ch of o.order || DEFAULT_ORDER) {
    const fn = send[ch]; if (!fn) continue;
    try { const r = await fn(); notes.push(r.info); if (r.ok) return { ok: true, via: ch, info: notes.join(" | ") }; }
    catch (e) { notes.push(`${ch} error ` + String(e).slice(0, 120)); }
  }
  return { ok: false, via: "", info: notes.join(" | ") || "no provider" };
}
