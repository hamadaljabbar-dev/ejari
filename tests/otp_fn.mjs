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

const msg = { url: 'https://msg.ejari.site/', key: 'MK' };
let f = mk(() => ({ status: 200 }));
let r = await deliver(f, { msg, wa, otpiqKey: 'K' }, '07701234567', '654321');
ck('default: otpiq first, backups not called', r.ok && r.via === 'otpiq' && f.calls.length === 1 && f.calls[0].u === 'https://api.otpiq.com/api/sms' && JSON.parse(f.calls[0].i.body).phoneNumber === '9647701234567');

f = mk((u) => u.includes('otpiq') ? { status: 500, body: 'no credit' } : { status: 200, body: '{"ok":true}' });
r = await deliver(f, { msg, wa, otpiqKey: 'K', otpiqProvider: 'sms' }, '07701234567', '654321');
ck('otpiq fails: backup is the msg service', r.ok && r.via === 'msg' && f.calls.length === 2 && f.calls[1].u === 'https://msg.ejari.site/v1/otp/deliver' && f.calls[1].i.headers.Authorization === 'Bearer MK' && JSON.parse(f.calls[1].i.body).code === '654321' && JSON.parse(f.calls[0].i.body).provider === 'sms' && r.info.includes('otpiq 500'));

f = mk((u) => u.includes('otpiq') ? new Error('net down') : u.includes('msg.ejari') ? { status: 502 } : { status: 200, body: '{"messages":[{}]}' });
r = await deliver(f, { msg, wa, otpiqKey: 'K' }, '07701234567', '654321');
ck('otpiq throws and msg fails: direct whatsapp last', r.ok && r.via === 'wa' && f.calls.length === 3 && f.calls[2].u.includes('graph.facebook.com/v21.0/123/messages') && f.calls[2].i.headers.Authorization === 'Bearer T' && r.info.includes('otpiq error') && r.info.includes('msg 502'));

f = mk(() => ({ status: 500 }));
r = await deliver(f, { msg, wa, otpiqKey: 'K' }, '07701234567', '654321');
ck('all fail: not ok, every attempt logged', !r.ok && f.calls.length === 3 && r.info.includes('otpiq 500') && r.info.includes('msg 500') && r.info.includes('wa 500'));

f = mk(() => ({ status: 200 }));
r = await deliver(f, { msg, otpiqKey: 'K', order: ['msg', 'otpiq', 'wa'] }, '07701234567', '654321');
ck('resend order: msg first when asked', r.ok && r.via === 'msg' && f.calls.length === 1);

f = mk(() => ({ status: 200 }));
r = await deliver(f, { wa: null, otpiqKey: 'K' }, '07701234567', '654321');
ck('only otpiq configured: current behaviour', r.ok && r.via === 'otpiq' && f.calls.length === 1);

f = mk(() => ({ status: 200 }));
r = await deliver(f, { wa: null, otpiqKey: '' }, '07701234567', '654321');
ck('nothing configured: fails cleanly, no request', !r.ok && f.calls.length === 0);

const leak = (await deliver(mk(() => ({ status: 401, body: 'bad' })), { msg, wa }, '07701234567', '1')).info;
ck('secrets never appear in the log text', !leak.includes('MK') && !leak.includes('"T"'));
console.log(`${pass}/${pass + fail}`);
process.exit(fail ? 1 : 0);
