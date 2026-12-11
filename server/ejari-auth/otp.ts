// One-time-code delivery. WhatsApp Cloud API first (authentication template), OTPIQ as the fallback.
// Pure functions: the caller passes fetch, so tests need no network.
export type Fetch = (url: string, init: { method: string; headers: Record<string, string>; body: string }) => Promise<{ ok: boolean; status: number; text(): Promise<string> }>;
export type WaCfg = { token: string; phoneId: string; template: string; lang: string };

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

export async function sendOtpiq(f: Fetch, key: string, provider: string, phone: string, code: string) {
  const r = await f("https://api.otpiq.com/api/sms", {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${key}` },
    body: JSON.stringify({ phoneNumber: intl(phone), smsType: "verification", verificationCode: code, provider }),
  });
  return { ok: r.ok, info: `otpiq ${r.status} ${(await r.text()).slice(0, 300)}` };
}

// Tries each configured channel in order; the first that accepts the message wins.
export async function deliver(f: Fetch, o: { wa?: WaCfg | null; otpiqKey?: string; otpiqProvider?: string }, phone: string, code: string) {
  const notes: string[] = [];
  if (o.wa) {
    try { const r = await sendWhatsApp(f, o.wa, phone, code); notes.push(r.info); if (r.ok) return { ok: true, via: "wa", info: notes.join(" | ") }; }
    catch (e) { notes.push("wa error " + String(e).slice(0, 120)); }
  }
  if (o.otpiqKey) {
    try { const r = await sendOtpiq(f, o.otpiqKey, o.otpiqProvider || "whatsapp-sms", phone, code); notes.push(r.info); if (r.ok) return { ok: true, via: "otpiq", info: notes.join(" | ") }; }
    catch (e) { notes.push("otpiq error " + String(e).slice(0, 120)); }
  }
  return { ok: false, via: "", info: notes.join(" | ") || "no provider" };
}
