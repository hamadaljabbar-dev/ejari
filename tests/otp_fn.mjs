// Unit test for one-time-code delivery (no network: fetch is injected).
import { waPayload, deliver, intl } from '../server/ejari-auth/otp.ts';
let pass = 0, fail = 0;
const ck = (n, c, d = '') => { c ? pass++ : fail++; console.log((c ? 'PASS ' : 'FAIL ') + n + (c ? '' : ' -- ' + d)); };
const wa = { token: 'T', phoneId: '123', template: 'ejari_otp', lang: 'ar' };
const mk = (map) => { const calls = []; const f = async (u, i) => { calls.push({ u, i }); const r = map(u, i); if (r instanceof Error) throw r; return { ok: r.status < 300, status: r.status, text: async () => r.body || '' }; }; f.calls = calls; return f; };

ck('intl: 07… becomes 964…', intl('07701234567') === '9647701234567');
const p = waPayload('07701234567', '123456', wa);
ck('payload: template, language and recipient', p.to === '9647701234567' && p.template.name === 'ejari_otp' && p.template.language.code === 'ar' && p.type === 'template');
ck('payload: code in body and in the copy button', p.template.components[0].parameters[0].text === '123456' && p.template.components[1].sub_type === 'url' && p.template.components[1].parameters[0].text === '123456');

let f = mk(() => ({ status: 200, body: '{"messages":[{}]}' }));
let r = await deliver(f, { wa, otpiqKey: 'K' }, '07701234567', '654321');
ck('whatsapp ok: sent by whatsapp, otpiq not called', r.ok && r.via === 'wa' && f.calls.length === 1 && f.calls[0].u.includes('graph.facebook.com/v21.0/123/messages') && f.calls[0].i.headers.Authorization === 'Bearer T');

f = mk((u) => u.includes('facebook') ? { status: 400, body: 'template not approved' } : { status: 200 });
r = await deliver(f, { wa, otpiqKey: 'K', otpiqProvider: 'sms' }, '07701234567', '654321');
ck('whatsapp rejects: falls back to otpiq', r.ok && r.via === 'otpiq' && f.calls.length === 2 && JSON.parse(f.calls[1].i.body).provider === 'sms' && r.info.includes('wa 400'));

f = mk((u) => u.includes('facebook') ? new Error('net down') : { status: 200 });
r = await deliver(f, { wa, otpiqKey: 'K' }, '07701234567', '654321');
ck('whatsapp throws: falls back to otpiq', r.ok && r.via === 'otpiq' && r.info.includes('wa error'));

f = mk(() => ({ status: 500 }));
r = await deliver(f, { wa, otpiqKey: 'K' }, '07701234567', '654321');
ck('both fail: not ok, both attempts logged', !r.ok && f.calls.length === 2 && r.info.includes('wa 500') && r.info.includes('otpiq 500'));

f = mk(() => ({ status: 200 }));
r = await deliver(f, { wa: null, otpiqKey: 'K' }, '07701234567', '654321');
ck('no whatsapp config: otpiq only (current behaviour)', r.ok && r.via === 'otpiq' && f.calls.length === 1 && JSON.parse(f.calls[0].i.body).phoneNumber === '9647701234567');

f = mk(() => ({ status: 200 }));
r = await deliver(f, { wa: null, otpiqKey: '' }, '07701234567', '654321');
ck('nothing configured: fails cleanly, no request', !r.ok && f.calls.length === 0);

ck('token never appears in the log text', !(await deliver(mk(() => ({ status: 401, body: 'bad' })), { wa }, '07701234567', '1')).info.includes('"T"'));
console.log(`${pass}/${pass + fail}`);
process.exit(fail ? 1 : 0);
