import http from 'k6/http';import {check} from 'k6';
export const options={stages:[{duration:'40s',target:200},{duration:'50s',target:500},{duration:'50s',target:1000},{duration:'50s',target:1500},{duration:'60s',target:2000},{duration:'20s',target:0}],
thresholds:{http_req_failed:[{threshold:'rate<0.05',abortOnFail:true,delayAbortEval:'10s'}],http_req_duration:[{threshold:'p(95)<3000',abortOnFail:true,delayAbortEval:'10s'}]}};
const H={headers:{apikey:__ENV.SB_KEY,Authorization:'Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImVrd2Jhc3hzcHdxeW5mZWx5aGtyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUyMDczMzAsImV4cCI6MjExMDc4MzMzMH0.aZP-buku2UZ5Lo6td7wqOkHHIe26xSAOiXxbOFQR6WM'}};
export default function(){const c=http.get('https://ekwbasxspwqynfelyhkr.supabase.co/rest/v1/props_public?select=id,data,updated_at',H);check(c,{ok:r=>r.status==200});}
