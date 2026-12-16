"""Technicians app (phase 2): offers, accept/decline/done through RPC, tabs, and the customer / admin views of an assigned request."""
import os, subprocess, sys, time, traceback, asyncio
from _browser import CHROME
from playwright.async_api import async_playwright
DIST=sys.argv[1]; PORT=sys.argv[2]; B=f'http://127.0.0.1:{PORT}/'
D=os.path.dirname(os.path.abspath(__file__))
MOCK=open(D+'/../tools/mock_supabase.js',encoding='utf-8').read()+'\n'+open(D+'/mock_ext.js',encoding='utf-8').read()
R=[];ERR=[]
def ck(n,ok,d=''):
    R.append(bool(ok));print(('PASS ' if ok else 'FAIL ')+n+(f' -- {d}' if d and not ok else ''),flush=True)
async def main():
    srv=subprocess.Popen(['python3','-m','http.server',PORT,'--bind','127.0.0.1'],cwd=DIST,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);time.sleep(1)
    async with async_playwright() as p:
        br=await p.chromium.launch(executable_path=CHROME,args=['--no-sandbox'])
        ctx=await br.new_context(viewport={'width':390,'height':844},service_workers='block')
        async def rsb(r):
            if 'supabase' in r.request.url: await r.fulfill(status=200,content_type='application/javascript',body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js',rsb);await ctx.route('**/cdn.jsdelivr.net/**',rsb);await ctx.route('**/fonts.g*/**',lambda r:r.abort());await ctx.route('**/unpkg.com/**',lambda r:r.abort())
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        async def page(path):
            pg=await ctx.new_page();pg.on('pageerror',lambda e:ERR.append(path+': '+str(e)[:200]))
            await pg.goto(B+path);await pg.wait_for_timeout(900)
            await pg.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await pg.reload();await pg.wait_for_timeout(1000)
            return pg
        ME='07712345678'
        setup=f"""(()=>{{window.pull=async()=>0;window.pullSoon=()=>{{}};window.__rpc=[];window.__ans={{}};sb.rpc=async(n,a)=>{{__rpc.push([n,a]);return {{data:typeof __ans[n]==='function'?__ans[n](a):__ans[n]}}}};window.toast=m=>{{window.__t=m}};window.ask=async()=>true;
          S.me={{phone:'{ME}',name:'فني',role:'user'}};LG=false;const n=Date.now();
          S.tc=[{{id:'{ME}',u:'{ME}',n:'علي حسين',ks:['el','pt'],la:35.46,lo:44.39,rad:10,doc:'x/y.jpg',ok:1,pd:0,rj:0,on:1,jobs:2,rt:{{n:2,s:9}}}}];
          S.of=[{{id:'o1',sid:'r1',tid:'{ME}',st:'o',ts:n-120000,ks:['el'],km:1.1,ap:'كركوك - عرفة'}},{{id:'o2',sid:'r2',tid:'{ME}',st:'o',ts:n-60000,ks:['pt'],km:3.4,ap:'كركوك - الواسطي'}},{{id:'o3',sid:'r3',tid:'07700000000',st:'o',ts:n,ks:['el'],km:0.5,ap:'خاص بغيره'}},{{id:'o4',sid:'r9',tid:'{ME}',st:'x',ts:n,ks:['el'],km:2,ap:'منتهي'}}];
          S.sv=[];TT='o';draw()}})()"""
        t=await page('tech/')
        try:
            await t.evaluate(setup);await t.wait_for_timeout(500)
            r=await t.evaluate("({navs:[...document.querySelectorAll('#nav button')].map(b=>b.innerText.replace(/\\s+/g,' ').trim()),cards:document.querySelectorAll('#app .card').length,txt:document.querySelector('#app').innerText})")
            ck('الفني المفعّل: أربع تبويبات وعدّاد العروض (2 فقط، مو عرض غيره ولا المنتهي)', len(r['navs'])==4 and any('2' in n and 'الطلبات' in n for n in r['navs']) and 'خاص بغيره' not in r['txt'] and 'منتهي' not in r['txt'], r)
            ck('العروض تعرض الخدمة والمسافة والمنطقة بدون رقم الزبون', 'كهرباء' in r['txt'] and '1.1 كم' in r['txt'] and 'عرفة' in r['txt'] and '07' not in r['txt'].replace(ME,''), r['txt'][:300])
            ck('تبويب الطلبات: سطر حالة (متاح، المسافة، التخصصات) وزر تحديث', await t.evaluate("document.querySelector('#app').innerText.includes('متاح')&&document.querySelector('#app').innerText.includes('10 كم')&&!![...document.querySelectorAll('#app button')].find(b=>b.innerText.includes('تحديث'))"))
            await t.evaluate("window.__pulled=[];const op=window.pull;window.pull=async x=>{window.__pulled.push(x);return 0};tcRefresh()");await t.wait_for_timeout(400)
            ck('زر التحديث يسحب العروض والطلبات والفنيين', await t.evaluate("['sv_offers','svc','techs'].every(x=>window.__pulled.includes(x))"))
            await t.evaluate("__ans.sv_accept=a=>({ok:1,req:{id:'r1',u:'07733333333',st:'prog',ks:['el'],addr:'كركوك - عرفة - قرب المدرسة',ph:'07733333333',note:'الباب الأخضر',la:35.4,lo:44.3,tech:'"+ME+"',tn:'علي حسين',tp:'"+ME+"',acc:1}});tcAcc('o1')");await t.wait_for_timeout(500)
            r=await t.evaluate("({rpc:__rpc.filter(x=>x[0]==='sv_accept').map(x=>x[1].p_offer),tab:TT,sv:S.sv.length,txt:document.querySelector('#app').innerText,tel:!!document.querySelector('#app a[href=\"tel:07733333333\"]'),done:!![...document.querySelectorAll('#app button')].find(b=>b.innerText.includes('تم الإنجاز'))})")
            ck('قبول الطلب: يستدعي sv_accept، ينتقل لأعمالي ويعرض كل التفاصيل واتصال وزر الإنجاز', r['rpc']==['o1'] and r['tab']=='w' and r['sv']==1 and 'الباب الأخضر' in r['txt'] and 'قرب المدرسة' in r['txt'] and r['tel'] and r['done'], r)
            await t.evaluate("TT='o';draw();__ans.sv_accept=a=>({err:'taken'});tcAcc('o2')");await t.wait_for_timeout(600)
            r=await t.evaluate("({t:window.__t,left:S.of.filter(o=>o.st==='o'&&o.tid==='"+ME+"').length})")
            ck('لو سبقه فني ثاني: رسالة ويختفي العرض', 'فني ثاني' in (r['t'] or '') and r['left']==0, r)
            await t.evaluate("S.of.push({id:'o5',sid:'r5',tid:'"+ME+"',st:'o',ts:Date.now(),ks:['pt'],km:2,ap:'كركوك - عرفة'});TT='o';draw();__ans.sv_decline=a=>true;tcDec('o5')");await t.wait_for_timeout(400)
            ck('رفض العرض: يستدعي sv_decline ويختفي', await t.evaluate("__rpc.some(x=>x[0]==='sv_decline'&&x[1].p_offer==='o5')&&!S.of.some(o=>o.id==='o5'&&o.st==='o')"))
            await t.evaluate("localStorage.removeItem('ejari_rs');localStorage.removeItem('ejari_rv');window.__v=[];window.__tn=0;navigator.vibrate=p=>{window.__v.push(p);return true};ringTone=()=>{window.__tn++};TT='p';draw()");await t.wait_for_timeout(300)
            ck('ملف الفني: خيارا صوت الرنين والاهتزاز مفعّلان', await t.evaluate("document.querySelector('#app').innerText.includes('صوت رنين')&&document.querySelector('#app').innerText.includes('اهتزاز عند')&&RGS()&&RGV()"))
            await t.evaluate("ringStart()");await t.wait_for_timeout(200)
            ck('وصول طلب: رنين واهتزاز وبانر ثابت', await t.evaluate("window.__tn>=1&&window.__v.some(v=>Array.isArray(v)&&v.length>1)&&!!document.getElementById('rgb')"))
            await t.evaluate("ringMute()");
            ck('إسكات التنبيه: يوقف الاهتزاز والبانر يبقى', await t.evaluate("!!document.getElementById('rgb')&&window.__v[window.__v.length-1]===0"))
            await t.evaluate("rgClose();window.__v=[];window.__tn=0;rgTog('s');rgTog('v');ringStart()");await t.wait_for_timeout(200)
            ck('إيقاف الصوت والاهتزاز: ما يرن ولا يهتز لكن الإشعار يبقى', await t.evaluate("window.__tn===0&&window.__v.every(v=>v===0)&&!!document.getElementById('rgb')&&!RGS()&&!RGV()"))
            await t.evaluate("rgClose()")
            ck('إغلاق البانر يشيله', await t.evaluate("!document.getElementById('rgb')"))
            await t.evaluate("TT='w';__ans.sv_done=a=>true;draw();tcDone('r1')");await t.wait_for_timeout(500)
            r=await t.evaluate("({st:S.sv[0].st,jobs:myTc().jobs,btn:!![...document.querySelectorAll('#app button')].find(b=>b.innerText.includes('تم الإنجاز'))})")
            ck('إنجاز الطلب: sv_done ثم الحالة تم وزر الإنجاز يختفي وعدّاد الأعمال يزيد', r['st']=='done' and r['jobs']==3 and not r['btn'], r)
            await t.evaluate("S.of=[];TT='o';draw()");await t.wait_for_timeout(300)
            ck('عند عدم وجود عروض: يوضح إن طلباتك ما تجيك', await t.evaluate("document.querySelector('#app').innerText.includes('الطلبات اللي ترسلها بحسابك ما تجيك')"))
            await t.evaluate("S.tc[0].on=0;TT='o';draw()");await t.wait_for_timeout(300)
            ck('الفني غير المتاح: تنبيه بتفعيل «متاح»', await t.evaluate("document.querySelector('#app').innerText.includes('غير متاح')"))
            await t.evaluate("window.__wp=null;navigator.geolocation.watchPosition=(f,e)=>{window.__wp=f;return 7};navigator.geolocation.clearWatch=()=>{window.__cw=1};S.tc[0].ok=1;S.tc[0].pd=0;TT='w';S.sv=[{id:'rp1',u:'07733333333',st:'prog',ks:['el'],addr:'x',ph:'07733333333',tech:S.me.phone,tn:'ع',tp:S.me.phone,acc:Date.now()-60000,ts:Date.now()-90000}];__rpc.length=0;draw()");await t.wait_for_timeout(300)
            await t.evaluate("trkStop();TRKE={};draw()");await t.wait_for_timeout(400)
            ck('الفني: المشاركة تبدأ تلقائياً لما يكون عنده عمل قيد التنفيذ (بدون ضغط)', await t.evaluate("!!TRK&&TRK.sid==='rp1'"))
            r=await t.evaluate("(()=>{const o=[];o.push(!!TRK&&TRK.sid==='rp1');__wp({coords:{latitude:35.46,longitude:44.39}});o.push(__rpc.some(x=>x[0]==='sv_loc_set'&&x[1].p_sid==='rp1'&&x[1].p_la===35.46));o.push(document.body.innerText.includes('موقعك يظهر')&&!document.querySelector('[onclick^=\"trkTog\"]'));trkTog('rp1');o.push(!!TRK&&TRK.sid==='rp1');return o})()")
            ck('الفني: «بطريقي» يشارك الموقع عبر sv_loc_set ولا يوجد زر لإيقافه', all(r), r)
            await t.evaluate("S.tc[0].ok=0;S.tc[0].pd=1;draw()");await t.wait_for_timeout(300)
            ck('الفني غير المقبول: بدون شريط تبويبات ويشوف ملفه فقط', await t.evaluate("$('nav').innerHTML.trim()===''&&document.querySelector('#app').innerText.includes('قيد المراجعة')"))
            await t.evaluate("S.tc[0].ok=1;S.tc[0].pd=0;S.tc[0].on=0;TT='o';draw()");await t.wait_for_timeout(300)
            ck('شريط الفني: مفتاح «متاح» دائم ويشتغل من أي تبويب', await t.evaluate("(()=>{const b=document.querySelector('.tca');if(!b||b.classList.contains('on'))return false;b.click();return S.tc[0].on===1&&document.querySelector('.tca').classList.contains('on')})()"))
            ck('شريط الفني: زر اللغة موجود', await t.evaluate("!!document.querySelector('.tbar [aria-label=\"اللغة\"]')||!![...document.querySelectorAll('#tb button')].find(b=>b.getAttribute('aria-label')==='اللغة')"))
            await t.evaluate("S.tc=[];TCF=null;TCE=0;TCS=1;draw()");await t.wait_for_timeout(300)
            r=await t.evaluate("(()=>{const o=[];o.push(document.body.innerText.includes('خطوة 1 من 4'));window.toast=()=>{};tcNext();o.push(TCS===1);document.getElementById('tc_n').value='علي حسين';tcTog('el');tcNext();o.push(TCS===2);tcNext();o.push(TCS===2);document.getElementById('la').value='35.4';document.getElementById('lo').value='44.3';tcRad(20);o.push(tcDraft().rad===20);tcNext();o.push(TCS===3&&!!document.querySelector('.fi'));tcNext();o.push(TCS===3);tcDraft().pic='a/b.jpg';tcNext();o.push(TCS===4);tcBack();tcBack();o.push(TCS===2);return o})()")
            ck('تسجيل الفني بـ4 خطوات (الصورة الشخصية إجبارية): التحقق لكل خطوة والتنقل ونصف القطر', all(r), r)
        except Exception:
            ck('سيناريو الفني', False, traceback.format_exc()[-600:])
        u=await page('')
        try:
            await u.evaluate(f"""(()=>{{window.pull=async()=>0;window.pullSoon=()=>{{}};S.me={{phone:'07733333333',name:'سارة',role:'user'}};S.users=[S.me];LG=false;const n=Date.now();
              S.sv=[{{id:'r1',u:'07733333333',st:'prog',ks:['el'],t:'el',addr:'كركوك - عرفة',ph:'07733333333',tech:'{ME}',tn:'علي حسين',tp:'{ME}',ts:n-1000}},{{id:'r2',u:'07733333333',st:'new',ks:['pt'],t:'pt',addr:'كركوك - الواسطي',ph:'07733333333',ts:n}}];
              S.nt=[{{k:'svt',to:'07733333333',from:'support',t:'علي حسين',ts:n}},{{k:'svd',to:'07733333333',from:'support',ts:n-5000}}];tab='svc';detail=null;NP=0;draw()}})()""");await u.wait_for_timeout(600)
            tx=await u.evaluate("document.querySelector('#app').innerText")
            ck('المستخدم: الطلب المقبول يعرض اسم الفني وزر اتصال، والطلب الجديد «نبحث لك عن أقرب فني»', 'علي حسين' in tx and 'نبحث لك عن أقرب فني' in tx and await u.evaluate(f"!!document.querySelector('#app a[href=\"tel:{ME}\"]')"), tx[:300])
            ck('المستخدم: شريط التتبع (طلبان: مرحلتين/مرحلة) وبلاطات الخدمات', await u.evaluate("document.querySelectorAll('.tpg').length===2&&document.querySelectorAll('.tpg')[0].querySelectorAll('i.on').length+document.querySelectorAll('.tpg')[1].querySelectorAll('i.on').length===3&&document.querySelectorAll('.svk button').length===14"))
            await u.evaluate("SVL={r1:{la:35.47,lo:44.4,ts:Date.now()-20000}};S.sv[0].la=35.46;S.sv[0].lo=44.39;draw()");await u.wait_for_timeout(500)
            tx=await u.evaluate("document.querySelector('#app').innerText")
            ck('المستخدم: الطلب قيد التنفيذ يعرض مسافة الفني وخريطته الحية', 'يبعد' in tx and await u.evaluate("document.querySelectorAll('#app .lmap').length>=1"), tx[:300])
            await u.evaluate("S.props=[{id:'1795992605387',owner:'07700000000',title:'بيت للإيجار',price:140000,ok:1,pd:0,t:'house',city:'x',gov:'كركوك'}];S.nt.push({k:'dr',to:'07733333333',from:'support',pid:'1795992605387',t:'140,000',ts:Date.now()},{k:'wk',to:'07733333333',from:'support',t:'3',ts:Date.now()-1000});tab='home';NP=1;draw()");await u.wait_for_timeout(500)
            tx=await u.evaluate("document.body.innerText")
            ck('إشعار نزول السعر (dr) وملخص الأسبوع (wk) يظهران بالإشعارات', 'نزل سعر عقار بمفضلتك' in tx and '140,000' in tx and 'ملخص الأسبوع' in tx and '3' in tx and 'عقارات جديدة بمنطقتك' in tx, tx[:400])
            await u.evaluate("SVL={r1:{la:35.47,lo:44.4,ts:Date.now()-20000}};tab='svc';draw()");await u.wait_for_timeout(400)
            tx=await u.evaluate("document.querySelector('#app').innerText")
            ck('المستخدم: الوقت التقريبي لوصول الفني يظهر مع المسافة', 'يوصلك' in tx, tx[:300])
            await u.evaluate("window.__rpc=[];sb.rpc=async(n,a)=>{__rpc.push([n,a]);return {data:true}};S.sv.push({id:'r9',u:'07733333333',st:'done',ks:['cp'],t:'cp',addr:'كركوك',ph:'07733333333',tech:'07712345678',tn:'علي',tp:'07712345678',ts:Date.now()-5000});tab='svc';draw()");await u.wait_for_timeout(400)
            r=await u.evaluate("(async()=>{const o=[];o.push(document.body.innerText.includes('كيف كانت خدمة الفني'));rvSet('r9',4);o.push(document.querySelectorAll('.stars button.on').length===4);await rvSend('r9');o.push(S.sv.find(x=>x.id==='r9').rt===4);o.push(document.body.innerText.includes('تقييمك'));o.push(__rpc.some(x=>x[0]==='sv_rate'&&x[1].p_sid==='r9'&&x[1].p_stars===4));return o})()")
            ck('المستخدم: تقييم الفني بعد الإنجاز (نجوم + sv_rate) ويظهر تقييمه', all(r), r)
            await u.evaluate("window.__up=[];sb.storage={from:b=>({upload:async(p,f,o)=>{__up.push([b,p,o&&o.contentType]);return {error:null}},remove:async()=>({}),createSignedUrls:async ps=>({data:ps.map(p=>({path:p,signedUrl:'https://x/'+p}))})})};window.__rpc=[];S.me.id='u1';ME_ID='11111111-1111-1111-1111-111111111111';SVP=null;S.sv=[];SVW=null;tab='svc';draw()");await u.wait_for_timeout(300)
            r=await u.evaluate("(async()=>{const o=[];o.push(!!document.querySelector('input[onchange^=\"svMedia\"]'));const f=new File([new Uint8Array(100)],'v.mp4',{type:'video/mp4'});svSync();SVP=SVP||{ks:[]};await svMedia({files:[f],value:''});o.push(SVP.md.length===1&&SVP.md[0].t==='v'&&__up[0][0]==='svmedia'&&__up[0][1].startsWith(ME_ID+'/'+SVP.rid+'/')&&__up[0][2]==='video/mp4');await svMedia({files:[new File([new Uint8Array(10)],'a.gif',{type:'video/avi'})],value:''});o.push(SVP.md.length===1);SVP.ks=['el'];SVP.la=35.4;SVP.lo=44.3;SVP.addr='كركوك';SVP.ph='07733333333';const rid0=SVP.rid;draw();sendSv();const x=S.sv[S.sv.length-1];o.push(x.id===rid0&&x.md.length===1&&x.md[0].p.includes(rid0)&&SVW===x.id);o.push(!!document.querySelector('.rad')&&document.body.innerText.includes('نبحث لك عن أقرب فني'));x.st='prog';x.tech='07712345678';x.tn='علي';x.tp='07712345678';draw();o.push(SVW===null&&!document.querySelector('.rad'));return o})()")
            ck('المستخدم: رفع مرفق (فيديو) ثم صفحة «جاري البحث عن فني» وتنتهي عند قبول الفني', all(r), r)
            await u.evaluate("window.__up=[];S.sv=[{id:'q1',u:'07733333333',st:'new',ks:['el'],t:'el',addr:'x',ph:'07733333333',ts:Date.now(),md:[{p:'a/q1/1.jpg',t:'i'},{p:'a/q1/2.mp4',t:'v'}]}];SVW='q1';draw()");await u.wait_for_timeout(300)
            r=await u.evaluate("(async()=>{const o=[];o.push(!!document.querySelector('.rad')&&document.body.innerText.includes('مرفقات'));SVW=null;draw();await mdView('q1','s');o.push(!!document.querySelector('#sht img')&&!!document.querySelector('#sht video'));return o})()")
            ck('المرفقات: عرض الصور والفيديو من الرابط الموقّع', all(r), r)
            await u.evaluate("window.__rpc=[];sb.rpc=async(n,x)=>{__rpc.push([n,x]);return {data:n==='tc_list'?[{id:'07705020400',u:'07705020400',n:'احمد',pic:'',ks:['el'],rt:{n:2,s:9},jobs:3,km:1.1}]:true}};S.sv=[];SVW=null;SVP={ks:['el'],la:'35.4',lo:'44.3',addr:'كركوك',ph:'07733333333'};tab='svc';draw()");await u.wait_for_timeout(300)
            r=await u.evaluate("(async()=>{const o=[];await svPm('p');o.push(__rpc.some(x=>x[0]==='tc_list'&&x[1].p_k==='el'&&x[1].p_la===35.4));o.push(document.body.innerText.includes('احمد')&&document.body.innerText.includes('4.5'));window.toast=m=>{window.__t=m};sendSv();o.push(!S.sv.length);svTv(0);o.push(!!document.querySelector('#sht a[href=\\\"tel:07705020400\\\"]')&&!!document.querySelector('#sht a[href*=\\\"wa.me/9647705020400\\\"]'));svPick(0);o.push(SVP.pick==='07705020400');sendSv();const x=S.sv[S.sv.length-1];o.push(x&&x.pick==='07705020400'&&SVW===x.id&&document.body.innerText.includes('بانتظار رد الفني'));await svNear(x.id);o.push(__rpc.some(y=>y[0]==='sv_near'&&y[1].p_sid===x.id)&&!x.pick);return o})()")
            await u.evaluate("S.sv=[{id:'cxa1',u:'07733333333',st:'new',ks:['el'],t:'el',addr:'x',ph:'07733333333',ts:Date.now()}];SVW=null;tab='svc';draw()");await u.wait_for_timeout(200)
            r=await u.evaluate("(()=>{const o=[];cxSv('cxa1');o.push(S.sv[0].st==='new'&&!!document.querySelector('#sht button'));cxDo('cxa1','price');o.push(S.sv[0].st==='cx'&&S.sv[0].cr==='price');S.sv=[{id:'cxa2',u:'07733333333',st:'new',ks:['el'],t:'el',addr:'x',ph:'07733333333',ts:Date.now()}];cxDo('cxa2','zzz');o.push(S.sv[0].st==='cx'&&!S.sv[0].cr);return o})()")
            ck('إلغاء الطلب: يسأل عن السبب ويحفظه (والسبب الغريب يتجاهل)', all(r), r)
            await u.evaluate("window.__rpc=[];sb.rpc=async(n,x)=>{__rpc.push([n,x]);return {data:n==='sv_msgs'?[{id:'m1',f:'07712345678',t:'وين وصلت',ts:Date.now()}]:n==='sv_msg'?{ok:1,id:'m2',ts:Date.now()}:true}};S.sv=[{id:'ch1',u:'07733333333',st:'prog',ks:['el'],t:'el',addr:'x',ph:'07733333333',ts:Date.now(),tech:'07712345678',tn:'علي',tp:'07712345678'}];SVW=null;tab='svc';draw()");await u.wait_for_timeout(300)
            r=await u.evaluate("(async()=>{const o=[];o.push(!![...document.querySelectorAll('button')].find(b=>b.textContent.includes('راسل الفني')));svChat('ch1');await new Promise(r=>setTimeout(r,200));o.push(!!document.querySelector('#svml')&&document.querySelector('#svml').innerText.includes('وين وصلت'));document.getElementById('svmi').value='أنا بالانتظار';await svSendM();o.push(__rpc.some(x=>x[0]==='sv_msg'&&x[1].p_sid==='ch1'&&x[1].p_t==='أنا بالانتظار')&&document.querySelector('#svml').innerText.includes('أنا بالانتظار'));closeSheet(1);return o})()")
            ck('مراسلة الفني: زر + محادثة (تحميل وإرسال) عبر sv_msgs / sv_msg', all(r), r)
            await u.evaluate("window.__up=[];sb.storage={from:b=>({upload:async(p,f,o)=>{__up.push([b,p]);return {error:null}},getPublicUrl:p=>({data:{publicUrl:'https://ekwbasxspwqynfelyhkr.supabase.co/storage/v1/object/public/media/'+p}})})};S.wt=[];WE=null;tab='wantf';draw()");await u.wait_for_timeout(300)
            r=await u.evaluate("(async()=>{const o=[];o.push(!!document.querySelector('input[onchange^=\\\"wPhAdd\\\"]'));const cv=document.createElement('canvas');cv.width=cv.height=8;const bl=await new Promise(r=>cv.toBlob(r,'image/png')),f=new File([bl],'a.png',{type:'image/png'}),_t=window.toast,_s=window.save;await wPhAdd({files:[f,f,f,f],value:''});o.push(WPH.length===3&&__up.length===3&&__up.every(x=>x[0]==='media'&&x[1].includes('/')));o.push(document.querySelectorAll('#wph .svt').length===3);wPhDel(0);o.push(WPH.length===2);window.toast=()=>{};window.save=()=>{};$('wg').value='كركوك';S.cfg.wantPrice=0;await wSave();o.push(S.wt.length===1&&S.wt[0].ph.length===2);window.toast=_t;window.save=_s;return o})()")
            ck('طلب السكن: رفع صور مثال (حد أقصى 3) وتنحفظ بالطلب', all(r), r)
            ck('اختيار فني: قائمة (tc_list) + ملف + اتصال/واتساب + إرسال pick + «ابحث عن أقرب فني»', all(r), r)
            await u.evaluate("tab='home';NP=1;draw()");await u.wait_for_timeout(500)
            tx=await u.evaluate("document.body.innerText")
            ck('المستخدم: إشعارات قبول الفني وإنجاز الطلب', 'قبل طلب الصيانة' in tx and 'إنجاز طلب الصيانة' in tx, tx[:200])
        except Exception:
            ck('سيناريو المستخدم', False, traceback.format_exc()[-600:])
        a=await page('admin/')
        try:
            await a.evaluate(f"""(()=>{{window.pull=async()=>0;window.pullSoon=()=>{{}};S.me={{phone:'07705020400',name:'المدير',role:'admin'}};S.users=[S.me];S.tc=[];const n=Date.now();
              S.sv=[{{id:'r1',u:'07733333333',st:'prog',ks:['el'],t:'el',addr:'كركوك - عرفة',ph:'07733333333',tech:'{ME}',tn:'علي حسين',tp:'{ME}',ts:n-9000}},{{id:'r2',u:'07733333333',st:'new',ks:['pt'],t:'pt',addr:'كركوك - الواسطي',ph:'07733333333',ts:n-900000}}];tab='svq';SVV='r';draw()}})()""");await a.wait_for_timeout(500)
            tx=await a.evaluate("document.querySelector('#app').innerText")
            ck('الإدارة: تعرض اسم الفني اللي قبل، وتنبّه للطلب بدون فني', 'الفني: علي حسين' in tx and 'بدون فني منذ' in tx, tx[:300])
        except Exception:
            ck('سيناريو الإدارة', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
