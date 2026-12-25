import http from 'k6/http';import {check} from 'k6';
export const options={stages:[{duration:'40s',target:200},{duration:'50s',target:500},{duration:'50s',target:1000},{duration:'50s',target:1500},{duration:'60s',target:2000},{duration:'20s',target:0}],
thresholds:{http_req_failed:[{threshold:'rate<0.05',abortOnFail:true,delayAbortEval:'10s'}],http_req_duration:[{threshold:'p(95)<3000',abortOnFail:true,delayAbortEval:'10s'}]}};
const H={headers:{apikey:__ENV.SB_KEY,Authorization:'Bearer '+__ENV.SB_KEY}};
export default function(){const c=http.get('https://ekwbasxspwqynfelyhkr.supabase.co/rest/v1/props_public?select=id,data,updated_at',H);check(c,{ok:r=>r.status==200});}
