// اختبار ضغط للقراءة فقط (بدون تسجيل دخول). يحاكي زائراً يفتح التطبيق ويتصفح.
//
// التشغيل (من جهازك، بعد تثبيت k6 من https://k6.io/docs/get-started/installation/):
//   الافتراضي: يمر عبر ejari.site/api/pub (نفس طريق الزوار الحقيقي، مع كاش Cloudflare)
//     k6 run tests/load_k6.js
//   مرحلة أخف للتجربة أولاً:
//     k6 run --stage 30s:20,1m:50,30s:0 tests/load_k6.js
//   قراءة مباشرة من Supabase (هذا يضغط على القاعدة نفسها، ولا يمثل الزوار، استعمله فقط لقياس القاعدة):
//     k6 run -e MODE=direct -e KEY=<المفتاح العام anon> tests/load_k6.js
//
// حذار: شغّله بساعة هادئة. راقب لوحة Supabase (Reports) ولوحة Cloudflare أثناء التشغيل.
import http from 'k6/http';
import { check, sleep } from 'k6';

const DIRECT = __ENV.MODE === 'direct';
const SITE = __ENV.SITE || 'https://ejari.site';
const SB = 'https://ekwbasxspwqynfelyhkr.supabase.co/rest/v1';
const H = { apikey: __ENV.KEY, Authorization: 'Bearer ' + __ENV.KEY };

export const options = {
  stages: [
    { duration: '1m', target: 100 },
    { duration: '3m', target: 500 },
    { duration: '3m', target: 1000 },
    { duration: '1m', target: 0 },
  ],
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<1500'],
  },
};

export default function () {
  const since = new Date(Date.now() - 3600e3).toISOString();
  const r = DIRECT
    ? http.batch([
        ['GET', SB + '/props_public?select=*&order=updated_at.desc&limit=200', null, { headers: H }],
        ['GET', SB + '/settings?select=*', null, { headers: H }],
        ['GET', SB + '/props_public?select=*&updated_at=gte.' + since, null, { headers: H }],
      ])
    : http.batch([
        ['GET', SITE + '/api/pub?t=props'],
        ['GET', SITE + '/api/pub?t=settings'],
        ['GET', SITE + '/api/pub?t=profiles'],
        ['GET', SITE + '/api/pub?t=anns'],
      ]);
  r.forEach((x) => check(x, { 'status 200': (v) => v.status === 200 }));
  sleep(Math.random() * 5 + 3);
}
