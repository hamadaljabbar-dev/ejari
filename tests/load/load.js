import http from 'k6/http';import {check} from 'k6';
export const options={stages:[{duration:'30s',target:20},{duration:'60s',target:100},{duration:'60s',target:200},{duration:'30s',target:0}],
thresholds:{http_req_failed:[{threshold:'rate<0.05',abortOnFail:true,delayAbortEval:'20s'}]}};
const H={headers:{apikey:__ENV.SB_KEY,Authorization:'Bearer '+__ENV.SB_KEY},tags:{}};
export default function(){
 const a=http.get('https://ejari.site/',{tags:{n:'page'}});check(a,{page:r=>r.status==200});
 const b=http.get('https://ejari.site/api/pub?t=props',{tags:{n:'pub'}});check(b,{pub:r=>r.status==200});
 const c=http.get('https://ekwbasxspwqynfelyhkr.supabase.co/rest/v1/props_public?select=id,data,updated_at',Object.assign({},H,{tags:{n:'db'}}));check(c,{db:r=>r.status==200});
}
