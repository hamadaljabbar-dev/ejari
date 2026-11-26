// اختبار ضغط للقراءة فقط (anon) - شغّله: k6 run -e KEY=<anon/publishable key> tests/load_k6.js
// حذار: شغّله على مشروع تجريبي/branch أو بساعة هادئة، وفعّل Spend cap قبله.
import http from 'k6/http';
import { check, sleep } from 'k6';

const URL = 'https://ekwbasxspwqynfelyhkr.supabase.co/rest/v1';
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
  const r = http.batch([
    ['GET', URL + '/props_public?select=*&order=updated_at.desc&limit=200', null, { headers: H }],
    ['GET', URL + '/settings?select=*', null, { headers: H }],
    ['GET', URL + '/props_public?select=*&updated_at=gte.' + since, null, { headers: H }],
  ]);
  r.forEach((x) => check(x, { 'status 200': (v) => v.status === 200 }));
  sleep(Math.random() * 5 + 3);
}
