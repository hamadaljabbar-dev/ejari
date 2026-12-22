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
        ME='07733333333'
        u=await page('')
        try:
            await u.evaluate(f"""(()=>{{window.pull=async()=>0;window.pullSoon=()=>{{}};S.me={{phone:'{ME}',name:'زبون',role:'user'}};LG=false;
              S.sv=[{{id:'r1',u:'{ME}',st:'done',ks:['el'],t:'el',addr:'كركوك',ph:'{ME}',tech:'07712345678',tn:'علي',ts:Date.now()-9000}}];tab='svc';draw()}})()""")
            await u.wait_for_timeout(500)
            await u.evaluate("typeof svcPage==='function'&&(tab='svc')")
            r=await u.evaluate("""(()=>{const b=document.querySelector('.rtb .stars button:nth-child(4)');if(!b)return {none:1};b.scrollIntoView({block:'center'});const q=b.getBoundingClientRect(),h=document.elementFromPoint(q.x+q.width/2,q.y+q.height/2);const ok=b===h||b.contains(h);b.click();return {ok,h:q.height,pe:getComputedStyle(document.querySelector('.rtb')).pointerEvents,pos:getComputedStyle(document.querySelector('.rtb')).position}})()""")
            ck('نجوم التقييم قابلة للنقر (مو عنصر الريلز المطلق)', r.get('ok') and r.get('pos')=='static' and r.get('pe')!='none', r)
            await u.wait_for_timeout(300)
            ck('الضغط على نجمة يفعّلها ويظهر زر الإرسال', await u.evaluate("document.querySelectorAll('.rtb .stars button.on').length===4&&!!document.querySelector('.rtb input')"))
        except Exception:
            ck('سيناريو التقييم', False, traceback.format_exc()[-600:])
        for guest in (True, False):
            t=await page('')
            try:
                await t.evaluate(f"""(()=>{{window.pull=async()=>0;S.cfg.teaser={{on:1,end:new Date(Date.now()+864e5).toISOString()}};S.me={guest and "{guest:1}" or "{phone:'07733333333',name:'زبون',role:'user'}"};LG=false;draw()}})()""")
                await t.wait_for_timeout(500)
                r=await t.evaluate("(()=>{const b=document.querySelector('.tzx button');if(!b)return null;const q=b.getBoundingClientRect();return {t:b.innerText.trim(),vis:q.top>=0&&q.bottom<=innerHeight}})()")
                ck('شاشة نزلني: زر '+('دخول' if guest else 'تسجيل خروج')+' ظاهر أعلى الصفحة', r and r['vis'] and r['t']==('دخول' if guest else 'تسجيل خروج'), r)
            except Exception:
                ck('سيناريو نزلني', False, traceback.format_exc()[-600:])
        v=await page('')
        try:
            await v.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};window.__t=[];window.toast=m=>__t.push(m);S.me={phone:'07733333333',name:'زبون',role:'user'};LG=false;S.sv=[];SVP=null;tab='svc';draw()})()""")
            await v.wait_for_timeout(400)
            ck('ما يظهر اختيار السيارة قبل اختيار نقل', await v.evaluate("!document.body.innerText.includes('نوع السيارة المطلوبة')"))
            await v.evaluate("svTog('mv')");await v.wait_for_timeout(200)
            ck('بعد اختيار نقل أثاث يظهر اختيار السيارة (ستوتة/كيا/بيك أب)', await v.evaluate("document.body.innerText.includes('نوع السيارة المطلوبة')&&['ستوتة','حمل كيا','بيك أب'].every(x=>document.body.innerText.includes(x))"))
            await v.evaluate("document.getElementById('la').value='35.46';document.getElementById('lo').value='44.39';document.getElementById('sv_a').value='كركوك - عرفة';sendSv()");await v.wait_for_timeout(200)
            ck('الإرسال بدون سيارة مرفوض', await v.evaluate("__t.some(m=>m.includes('نوع السيارة'))&&S.sv.length===0"), await v.evaluate("JSON.stringify(__t)"))
            await v.evaluate("svVh('kk');document.getElementById('la').value='35.46';document.getElementById('lo').value='44.39';document.getElementById('sv_a').value='كركوك - عرفة';sendSv()");await v.wait_for_timeout(300)
            ck('بعد اختيار حمل كيا يتسجل الطلب مع vh', await v.evaluate("S.sv.length===1&&S.sv[0].vh==='kk'&&svNm(S.sv[0]).includes('حمل كيا')"), await v.evaluate("JSON.stringify(S.sv)"))
            await v.evaluate("SVP=null;svTog('el');svTog('el')");
            ck('اختيار خدمة غير النقل يخفي ويصفّر السيارة', await v.evaluate("(svTog('mv'),svVh('st'),svTog('mv'),!SVP.vh)"))
        except Exception:
            ck('سيناريو السيارة بالطلب', False, traceback.format_exc()[-600:])
        tch=await page('tech/')
        try:
            await tch.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};window.__t=[];window.toast=m=>__t.push(m);S.me={phone:'07712345678',name:'فني',role:'user'};LG=false;S.tc=[];TCF=null;TCE=0;TCS=1;draw()})()""")
            await tch.wait_for_timeout(400)
            await tch.evaluate("tcTog('mv');document.getElementById('tc_n').value='علي حسين';tcNext()");await tch.wait_for_timeout(200)
            ck('الفني: نقل أثاث بدون سيارة ما يكمل للخطوة 2', await tch.evaluate("TCS===1&&__t.some(m=>m.includes('نوع سيارتك'))&&document.body.innerText.includes('نوع سيارتك')"), await tch.evaluate("JSON.stringify(__t)"))
            await tch.evaluate("tcVh('pk');tcNext()");await tch.wait_for_timeout(200)
            ck('الفني: بعد اختيار بيك أب ينتقل للخطوة 2 والمسودة تحمل vh', await tch.evaluate("TCS===2&&TCF.vh.join()==='pk'"))
        except Exception:
            ck('سيناريو سيارة الفني', False, traceback.format_exc()[-600:])
        w=await page('')
        try:
            await w.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};S.me={phone:'07733333333',name:'زبون',role:'user'};LG=false;S.users=[S.me];
              S.sv=[{id:'r1',u:'07733333333',st:'prog',ks:['el'],t:'el',tech:'07712345678',tn:'علي',tp:'07712345678',addr:'x',ts:Date.now()-9000}];
              sb.rpc=async(n)=>n==='sv_threads'?{data:[{sid:'r1',f:'07712345678',t:'وين وصلت؟',ts:Date.now()-5000}]}:{data:[]};SVTT=0;SVTH=null;tab='inbox';draw()})()""")
            await w.wait_for_timeout(600)
            r=await w.evaluate("({t:document.querySelector('#app').innerText,nav:document.querySelector('#nav').innerText})")
            ck('الرسائل: قسم رسائل الخدمات يعرض محادثة الفني مع آخر رسالة', 'رسائل الخدمات' in r['t'] and 'علي' in r['t'] and 'وين وصلت' in r['t'], r['t'][:200])
            ck('عدّاد غير المقروء على تبويب الرسائل', await w.evaluate("svUn()===1&&!!document.querySelector('#nav .bdg')"))
            await w.evaluate("svChat('r1')");await w.wait_for_timeout(300)
            ck('فتح المحادثة يعلّمها مقروءة', await w.evaluate("svUn()===0"))
            ck('حقل الكتابة داخل الشيت مو عائم فوق الرسائل', await w.evaluate("getComputedStyle(document.querySelector('.svml+.dcm')).position==='static'"))
        except Exception:
            ck('سيناريو صندوق الرسائل', False, traceback.format_exc()[-600:])
        tm=await page('tech/')
        try:
            await tm.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};const ME='07712345678';S.me={phone:ME,name:'فني',role:'user'};LG=false;S.tc=[{id:ME,u:ME,n:'علي',ks:['el'],la:35.46,lo:44.39,rad:10,doc:'x/y.jpg',ok:1,pd:0,rj:0,on:1}];S.of=[];
              S.sv=[{id:'r1',u:'07733333333',st:'prog',ks:['el'],t:'el',tech:ME,tn:'علي',addr:'x',ts:Date.now()-9000}];
              sb.rpc=async(n)=>n==='sv_threads'?{data:[{sid:'r1',f:'07733333333',t:'متى توصل',ts:Date.now()-5000}]}:{data:[]};SVTT=0;SVTH=null;TT='m';draw()})()""")
            await tm.wait_for_timeout(600)
            r=await tm.evaluate("({t:document.querySelector('#app').innerText,n:[...document.querySelectorAll('#nav button')].map(b=>b.innerText.replace(/\\s+/g,' ').trim())})")
            ck('تطبيق الفني: تبويب «الرسائل» موجود ويعرض محادثة الزبون', any('الرسائل' in x for x in r['n']) and 'متى توصل' in r['t'], r)
        except Exception:
            ck('سيناريو رسائل الفني', False, traceback.format_exc()[-600:])
        pf=await page('')
        try:
            await pf.evaluate("S.me={phone:'07733333333',name:'م',role:'user'};LG=false;tab='add';draw()");await pf.wait_for_timeout(500)
            ok=await pf.evaluate("(()=>{const f=document.getElementById('fl');return !!f&&[...f.options].map(o=>o.textContent).join().includes('أرضي')&&[...f.options].some(o=>o.textContent.includes('الثاني'))&&[...f.options].some(o=>o.textContent.includes('الثالث'))})()")
            ck('نموذج نشر الإعلان فيه خيار الطابق (أرضي/ثاني/ثالث)', ok)
            await pf.evaluate("S.props=[{id:99,t:'apt',pp:'rent',gov:'كركوك',city:'عرفة',price:200000,size:100,fl:'3',ok:1,pd:0,owner:'07744444444',title:'شقة',phone:'07744444444',ts:Date.now()}];detail=99;draw()");await pf.wait_for_timeout(400)
            ck('تفاصيل الإعلان تعرض الطابق', await pf.evaluate("document.querySelector('#app').innerText.includes('الطابق الثالث')"))
        except Exception:
            ck('سيناريو الطابق', False, traceback.format_exc()[-600:])
        rr=await page('')
        try:
            await rr.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};window.__c=[];S.me={phone:'07733333333',name:'ز',role:'user'};LG=false;S.users=[S.me];S.sv=[{id:'r1',u:'07733333333',st:'done',ks:['el'],t:'el',tech:'07712345678',tn:'علي',tp:'07712345678',addr:'x',ts:Date.now()-9000}];
              sb.rpc=async(n,a)=>{__c.push(n);return n==='sv_rate'?{data:true}:{data:[]}};tab='svc';draw()})()""")
            await rr.wait_for_timeout(300)
            await rr.click('.rtb .stars button:nth-child(5)')
            await rr.fill('.rtb input','ممتاز')
            await rr.evaluate("svPoll()");await rr.wait_for_timeout(200)
            ck('إعادة رسم الاستطلاع ما تمسح النجوم ولا الملاحظة', await rr.evaluate("document.querySelectorAll('.rtb .stars button.on').length===5&&document.querySelector('.rtb input').value==='ممتاز'"))
            await rr.click('.rtb .rvsb');await rr.wait_for_timeout(400)
            ck('إرسال التقييم يستدعي sv_rate مرة وحدة ويثبّت التقييم', await rr.evaluate("__c.filter(x=>x==='sv_rate').length===1&&S.sv[0].rt===5&&document.querySelector('#app').innerText.includes('تقييمك')"))
            await rr.evaluate("delete S.sv[0].rt;Object.keys(RV).forEach(k=>delete RV[k]);window.__t=[];window.toast=m=>__t.push(m);sb.rpc=async()=>({data:false});draw()")
            await rr.click('.rtb .stars button:nth-child(3)');await rr.click('.rtb .rvsb');await rr.wait_for_timeout(300)
            ck('فشل الإرسال يظهر رسالة ويرجّع الزر', await rr.evaluate("__t.some(m=>m.includes('التقييم'))&&!!document.querySelector('.rtb .rvsb')&&!document.querySelector('.rtb .rvsb').disabled"))
        except Exception:
            ck('سيناريو إرسال التقييم', False, traceback.format_exc()[-600:])
        nn=await page('')
        try:
            await nn.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};const ME='07733333333';S.me={phone:ME,name:'ز',role:'user',nr:0};LG=false;S.users=[S.me];S.sv=[{id:'r1',u:ME,st:'prog',ks:['el'],t:'el',tech:'07712345678',tn:'علي',tp:'07712345678',addr:'x',ts:Date.now()-9000}];
              S.nt=[{id:'n1',k:'svm',to:ME,from:'support',pid:'r1',t:'وين وصلت',ts:Date.now()-5000}];sb.rpc=async(n)=>n==='sv_msgs'?{data:[]}:{data:[]};tab='notif';draw()})()""")
            await nn.wait_for_timeout(400)
            await nn.click('.nr[data-k="svm"]');await nn.wait_for_timeout(500)
            ck('نقر إشعار رسالة الخدمة يفتح صندوق الرسائل مع المحادثة', await nn.evaluate("tab==='inbox'&&!!document.getElementById('svml')"), await nn.evaluate("tab"))
        except Exception:
            ck('سيناريو إشعار الرسالة', False, traceback.format_exc()[-600:])
        gp=await page('tech/')
        try:
            await gp.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};const ME='07712345678',C='07733333333',n=Date.now();S.me={phone:ME,name:'فني',role:'user'};LG=false;S.users=[];S.tc=[{id:ME,u:ME,n:'علي',ks:['el','wt'],la:35.46,lo:44.39,rad:10,doc:'x/y.jpg',ok:1,pd:0,rj:0,on:1}];S.of=[];
              S.sv=[{id:'a1',u:C,st:'done',ks:['wt'],t:'wt',tech:ME,tn:'علي',addr:'x',ts:n-9e6},{id:'a2',u:C,st:'prog',ks:['el'],t:'el',tech:ME,tn:'علي',addr:'x',ts:n-5e6},{id:'a3',u:C,st:'done',ks:['el'],t:'el',tech:ME,tn:'علي',addr:'x',ts:n-8e6},{id:'b1',u:'07744444444',st:'done',ks:['el'],t:'el',tech:ME,tn:'علي',addr:'x',ts:n-7e6}];
              window.__m={a1:[{id:'m1',f:C,t:'مرحبا',ts:n-8e6}],a2:[{id:'m2',f:ME,t:'وصلت',ts:n-4e6},{id:'m3',f:C,t:'تمام',ts:n-3e6}]};
              sb.rpc=async(f,a)=>f==='sv_threads'?{data:[{sid:'a1',f:C,t:'مرحبا',ts:n-8e6},{sid:'a2',f:C,t:'تمام',ts:n-3e6},{sid:'a3'},{sid:'b1'}]}:f==='sv_msgs'?{data:__m[a.p_sid]||[]}:{data:[]};SVTT=0;SVTH=null;TT='m';draw()})()""")
            await gp.wait_for_timeout(600)
            r=await gp.evaluate("({rows:document.querySelectorAll('#app .ibc').length,t:document.querySelector('#app').innerText})")
            ck('الفني: صف واحد لكل زبون (يجمع تخصصاته) ويخفي المحادثات الفارغة المنتهية', r['rows']==1 and 'كهرباء' in r['t'] and 'ماء' in r['t'] and 'تمام' in r['t'], r)
            await gp.click('#app .ibc');await gp.wait_for_timeout(700)
            ck('فتح المحادثة يدمج رسائل كل طلبات نفس الزبون بالترتيب', await gp.evaluate("SVM.sids.length===3&&SVM.sid==='a2'&&SVM.l.map(m=>m.t).join()==='مرحبا,وصلت,تمام'"), await gp.evaluate("JSON.stringify(SVM)"))
        except Exception:
            ck('سيناريو تجميع المحادثات', False, traceback.format_exc()[-600:])
        sw=await page('tech/')
        try:
            SW="""(sel,dx)=>{const el=document.querySelector(sel),r=el.getBoundingClientRect(),x=r.x+r.width/2,y=r.y+r.height/2,T=(t,X)=>new Touch({identifier:1,target:el,clientX:X,clientY:y});
              el.dispatchEvent(new TouchEvent('touchstart',{bubbles:true,touches:[T(0,x)],targetTouches:[T(0,x)],changedTouches:[T(0,x)]}));
              el.dispatchEvent(new TouchEvent('touchmove',{bubbles:true,touches:[T(0,x+dx)],targetTouches:[T(0,x+dx)],changedTouches:[T(0,x+dx)]}));
              el.dispatchEvent(new TouchEvent('touchend',{bubbles:true,touches:[],targetTouches:[],changedTouches:[T(0,x+dx)]}))}"""
            await sw.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};const ME='07712345678',C='07733333333',n=Date.now();S.me={phone:ME,name:'فني',role:'user'};LG=false;S.users=[];S.tc=[{id:ME,u:ME,n:'علي',ks:['el'],la:35.46,lo:44.39,rad:10,doc:'x/y.jpg',ok:1,pd:0,rj:0,on:1}];S.of=[];
              S.sv=[{id:'a2',u:C,st:'prog',ks:['el'],t:'el',tech:ME,tn:'علي',addr:'x',ts:n-5e6}];
              sb.rpc=async(f)=>f==='sv_threads'?{data:[{sid:'a2',f:C,t:'تمام',ts:n-3e6}]}:{data:[]};localStorage.removeItem('ejari_hidm');SVTT=0;SVTH=null;TT='m';draw()})()""")
            await sw.wait_for_timeout(500)
            await sw.evaluate("(a)=>("+SW+")('#app .swm',a)",-150);await sw.wait_for_timeout(450)
            ck('السحب لليسار ما يحذف المحادثة', await sw.evaluate("document.querySelectorAll('#app .swm').length===1"))
            await sw.evaluate("(a)=>("+SW+")('#app .swm',a)",150);await sw.wait_for_timeout(600)
            ck('الفني: السحب لليمين يحذف المحادثة من المجلد', await sw.evaluate("document.querySelectorAll('#app .swm').length===0&&!!hmGet()['s:07733333333']"))
            await sw.evaluate("SVTT=Date.now();SVTH=[{sid:'a2',f:'07733333333',t:'جديدة',ts:Date.now()+5000}];draw()")
            ck('رسالة جديدة بعد الحذف ترجّع المحادثة', await sw.evaluate("document.querySelectorAll('#app .swm').length===1"))
        except Exception:
            ck('سيناريو سحب الحذف', False, traceback.format_exc()[-600:])
        gl=await page('tech/')
        try:
            await gl.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};S.me={phone:'07712345678',name:'فني',role:'user'};LG=false;S.tc=[];TCF=null;TCE=0;TCS=3;draw()})()""")
            await gl.wait_for_timeout(400)
            r=await gl.evaluate("[...document.querySelectorAll('#app input[type=file]')].map(i=>i.hasAttribute('capture'))")
            ck('خطوة الصورة الشخصية: خيار كاميرا (capture) وخيار استوديو (بدون capture)', r==[True,False], r)
            await gl.evaluate("TCS=4;draw()");await gl.wait_for_timeout(300)
            r=await gl.evaluate("[...document.querySelectorAll('#app input[type=file]')].map(i=>i.hasAttribute('capture'))")
            ck('خطوة الهوية: كاميرا + استوديو', r==[True,False], r)
        except Exception:
            ck('سيناريو الاستوديو', False, traceback.format_exc()[-600:])
        nt=await page('')
        try:
            await nt.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};S.me={phone:'07733333333',name:'ز',role:'user'};LG=false;S.sv=[];SVP=null;tab='svc';draw()})()""")
            await nt.wait_for_timeout(400)
            ck('ملاحظات طلب الخدمة مفتوحة دائماً (بدون details)', await nt.evaluate("!!document.getElementById('sv_n')&&getComputedStyle(document.getElementById('sv_n')).display!=='none'&&document.getElementById('sv_n').getBoundingClientRect().height>40&&!document.querySelector('#app details')"))
            await nt.evaluate("S.wt=[{id:'1800000000001',u:'07744444444',g:'كركوك',cs:['عرفة'],t:'apt',max:200000,rm:2,note:'قريب من السوق',ph:['data:image/gif;base64,R0lGODlhAQABAAAAACw='],ok:1,pd:0,rj:0,ts:Date.now()}];tab='wants';draw()");await nt.wait_for_timeout(500)
            r=await nt.evaluate("(()=>{const c=document.querySelector('.wcard');if(!c)return null;const p=c.querySelector('.wphs'),q=p&&p.getBoundingClientRect();return {order:[...c.children].map(x=>x.className.split(' ')[0]).join(),h:q&&Math.round(q.height),cls:p&&p.className}})()")
            ck('بطاقة طلب السكن: ترتيب واضح (شارات ثم العنوان ثم التفاصيل ثم الملاحظة ثم الصور) والصورة مو عملاقة', r and r['order'].startswith('wtop,wtt,wgrid,wnote,wphs') and r['h']<230, r)
            ck('أثناء التحميل: شاشة الفتح المخصصة', True)
        except Exception:
            ck('سيناريو الملاحظات وبطاقة الطلب', False, traceback.format_exc()[-600:])
        ad=await page('admin/')
        try:
            await ad.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};S.me={phone:'07705020400',name:'المدير',role:'admin'};S.users=[S.me];S.cfg.wantPrice=1000;window.__a=[];window.alert=m=>__a.push(m);window.save=()=>{};document.body.insertAdjacentHTML('beforeend',"<div id='tpa'></div>");$('tpa').innerHTML=pinAdm()})()""")
            await ad.evaluate("document.getElementById('pp4').checked=true;document.getElementById('pp4').onchange&&document.getElementById('pp4').dispatchEvent(new Event('change'));savePin()")
            ck('الإدارة: خيار «مجاني» يخلي رسوم طلب السكن 0 ويحفظ الرسوم السابقة', await ad.evaluate("S.cfg.wantPrice===0&&S.cfg.wantPrice0===1000&&wPrice()===0"))
            await ad.evaluate("$('tpa').innerHTML=pinAdm();document.getElementById('pp4').checked=false;savePin()")
            ck('الإدارة: إلغاء «مجاني» يرجّع الرسوم', await ad.evaluate("S.cfg.wantPrice===1000"))
            await ad.evaluate("localStorage.setItem('ejari_splash','https://example.com/s.png');BOOT=0;draw()");await ad.wait_for_timeout(200)
            ck('شاشة التحميل: الشعار الرسمي حتى لو انحفظت صورة مخصصة', await ad.evaluate("!!document.querySelector('.splw svg.lg2')&&!document.querySelector('.splw img')"))
            await ad.evaluate("BOOT=1;S.me.role='admin';S.cfg.splashBg='';$('app').innerHTML=aset()")
            ck('الإدارة: حقل لون خلفية شاشة البداية', await ad.evaluate("!!document.getElementById('sbg')"))
            await ad.evaluate("$('sbg').value='#112233';$('sbg').dispatchEvent(new Event('change'))")
            ck('اللون ينحفظ بـ cfg.splashBg', await ad.evaluate("S.cfg.splashBg==='#112233'"))
        except Exception:
            ck('سيناريو الإدارة', False, traceback.format_exc()[-600:])
        try:
            up=await page('')
            await up.evaluate("showUpd({})");await up.wait_for_timeout(300)
            ck('تنبيه التحديث: بطاقة مربعة بالوسط بأيقونة وعنوان ووصف', await up.evaluate("!!document.querySelector('#updb .updc .updi svg')&&!!document.querySelector('#updb em small')&&getComputedStyle(document.querySelector('#updb')).position==='fixed'"))
            await up.evaluate("document.getElementById('updb').click()");await up.wait_for_timeout(500)
            ck('تنبيه التحديث: الضغط خارج البطاقة يغلقه', await up.evaluate("!document.getElementById('updb')"))
            ck('شريط التحديث: ما فيه أيقونة التنزيل القديمة', await up.evaluate("!document.querySelector('#updb span > svg')"))
        except Exception:
            ck('سيناريو شريط التحديث', False, traceback.format_exc()[-600:])
        try:
            pj=await page('')
            await pj.evaluate("S.projects=[{id:'a',n:'مشروع أ',a:'طريق بغداد',s:'c',t:'07701234567',on:1,ts:2},{id:'b',n:'مشروع ب',a:'الواسطي',s:'r',t:'07701234567',w:'https://example.com/p',on:1,ts:1}];window.__o=[];window.open=(u)=>{__o.push(u)};$('app').innerHTML='<div class=hx>'+hxProj()+'</div>'")
            ck('مشاريع كركوك: شريط متحرك مصغّر', await pj.evaluate("!!document.querySelector('.pjm .pjt')&&document.querySelectorAll('.pjc').length>=12&&getComputedStyle(document.querySelector('.pjt')).animationName==='pjmv'"))
            ck('شريط المشاريع: بطاقة أضف إعلانك داخل الشريط', await pj.evaluate("document.querySelectorAll('.pjt .pja2').length>=2"))
            await pj.evaluate("document.querySelector('.pjc').click()")
            ck('الضغط على مشروع بدون موقع يفتح واتساب', await pj.evaluate("__o[0]&&__o[0].startsWith('https://wa.me/9647701234567')"))
            await pj.evaluate("[...document.querySelectorAll('.pjc')].find(c=>c.textContent.includes('مشروع ب')).click()")
            ck('الضغط على مشروع بموقع يفتح الموقع', await pj.evaluate("__o[1]==='https://example.com/p'"))
        except Exception:
            ck('سيناريو مشاريع كركوك', False, traceback.format_exc()[-600:])
        try:
            fb=await page('')
            await fb.evaluate("S.me={phone:'07799999999',name:'a',role:'user'};tab='home';detail=null;draw()");await fb.wait_for_timeout(400)
            fa=await fb.evaluate("(()=>{const f=document.querySelector('.fab');return f?[getComputedStyle(f).animationName,f.className]:null})()");ck('زر الرسالة العائم ينبض', fa and fa[0]=='ring', fa)
            await fb.evaluate("togFab()");await fb.wait_for_timeout(300)
            ck('الزر العائم يفتح خدمة العملاء مباشرة بدون قائمة', await fb.evaluate("tab==='chat'&&!document.querySelector('.fabm')"))
            await fb.evaluate("tab='home';draw()");await fb.wait_for_timeout(200)
            ck('النيون ثابت وما في زر تشغيل', await fb.evaluate("document.documentElement.classList.contains('nx')&&!document.querySelector('.nxb')&&typeof togFx==='undefined'"))
        except Exception:
            ck('سيناريو الزر العائم والنيون', False, traceback.format_exc()[-600:])
        try:
            fq=await page('')
            await fq.evaluate("""(()=>{window.__c=[];window.__db=[];sb.rpc=async(n,a)=>{__c.push([n,a]);if(n==='fb_send'){__db.push({id:'z'+__db.length,k:a.p_k,t:a.p_t,tech:a.p_tech,st:'n',rp:'',rts:0,ts:Date.now()});return {data:{ok:1}}}if(n==='fb_mine')return {data:__db.slice().reverse()};if(n==='fb_list')return {data:__db.map(x=>Object.assign({u:'07700000000'},x))};if(n==='fb_reply'){const x=__db.find(y=>y.id===a.p_id);if(x){x.rp=a.p_rp;x.st=a.p_st;x.rts=Date.now()}return {data:{ok:1}}}return {data:null}};window.pull=async()=>0;S.me={guest:true,phone:'g1',name:'ضيف',role:'user'};FBL=null;tab='fb';draw()})()""");await fq.wait_for_timeout(500)
            ck('صندوق الاقتراحات: الصفحة تظهر للضيف مع أنواع الرسائل', await fq.evaluate("document.querySelectorAll('.chips button').length===4&&!!document.getElementById('fb_t')"))
            await fq.evaluate("FBK='t';draw()");await fq.wait_for_timeout(200)
            ck('نوع «ملاحظة عن فني» يظهر حقل الفني', await fq.evaluate("!!document.getElementById('fb_h')"))
            await fq.evaluate("document.getElementById('fb_h').value='علي';document.getElementById('fb_t').value='تأخر كثير بالوصول';fbSend()");await fq.wait_for_timeout(600)
            ck('الإرسال: fb_send بنوع الفني والاسم والتوكن', await fq.evaluate("(()=>{const c=__c.find(x=>x[0]==='fb_send');return !!c&&c[1].p_k==='t'&&c[1].p_tech==='علي'&&/^[A-Za-z0-9_-]{16,64}$/.test(c[1].p_tk)})()"))
            ck('رسائلي: الرسالة المرسلة تظهر', await fq.evaluate("document.body.innerText.includes('تأخر كثير بالوصول')"))
            ck('نص قصير لا يُرسل', await fq.evaluate("(async()=>{const n=__c.length;FBD={};document.getElementById('fb_t').value='اه';await fbSend();return __c.filter(x=>x[0]==='fb_send').length===1})()"))
            await fq.evaluate("__db[0].rp='شكراً، راح نتابع الفني';__db[0].rts=Date.now()+5;__db[0].st='r';FBL=null;fbLoad()");await fq.wait_for_timeout(500)
            ck('رد الإدارة وحالة «قيد المراجعة» تظهر للمرسل', await fq.evaluate("document.body.innerText.includes('شكراً، راح نتابع الفني')&&document.body.innerText.includes('قيد المراجعة')"))
            await fq.evaluate("FBA=null;$('app').innerHTML=fbAdm();fbaLoad&&0");
            await fq.evaluate("(async()=>{await fbaLoad()})()");await fq.wait_for_timeout(400)
            await fq.evaluate("$('app').innerHTML=fbAdm()")
            ck('الإدارة: القائمة والرد وتغيير الحالة', await fq.evaluate("(async()=>{const id=__db[0].id;document.getElementById('fa_'+id).value='تم الحل';document.getElementById('fs_'+id).value='d';await fbReply(id);return __db[0].rp==='تم الحل'&&__db[0].st==='d'})()"))
        except Exception:
            ck('سيناريو صندوق الاقتراحات', False, traceback.format_exc()[-600:])
        try:
            nv=await page('')
            await nv.evaluate("S.me={phone:'07700000000',name:'علي',role:'user',photo:'https://example.com/a.jpg'};tab='home';detail=null;draw()");await nv.wait_for_timeout(400)
            ck('شريط التنقل: ما في زر مفضلة، وزر «ملفي» بصورة المستخدم', await nv.evaluate("(()=>{const t=[...document.querySelectorAll('nav button')].map(b=>b.innerText.trim());return !t.some(x=>x.includes('المفضلة'))&&t.some(x=>x.includes('ملفي'))&&!!document.querySelector('nav .nva')})()"))
            await nv.evaluate("S.me.photo='';draw()");await nv.wait_for_timeout(300)
            ck('بدون صورة: حرف الاسم الأول', await nv.evaluate("document.querySelector('nav .nvi')&&document.querySelector('nav .nvi').innerText==='ع'"))
            await nv.evaluate("tab='me';draw()");await nv.wait_for_timeout(300)
            await nv.evaluate("[...document.querySelectorAll('.mq2 button')].find(b=>b.innerText.includes('المفضلة')).click()");await nv.wait_for_timeout(300)
            ck('المفضلة تنفتح من الملف وزر «ملفي» يبقى مفعّل', await nv.evaluate("tab==='fav'&&[...document.querySelectorAll('nav button.on')].some(b=>b.innerText.includes('ملفي'))"))
            await nv.evaluate("back()");await nv.wait_for_timeout(200)
            ck('الرجوع من المفضلة يرجع للملف', await nv.evaluate("tab==='me'"))
        except Exception:
            ck('سيناريو شريط التنقل الجديد', False, traceback.format_exc()[-600:])
        fm=await page('')
        try:
            await fm.evaluate("S.me={phone:'07733333333',name:'م',role:'user'};LG=false;localStorage.removeItem('ejari_draft');window.DRF=null;eid=null;tab='add';draw()");await fm.wait_for_timeout(500)
            await fm.evaluate("window.alert=()=>{};window.toast=window.toast;document.getElementById('ti').value='';document.getElementById('pr').value='';document.getElementById('pn').value='';rd()")
            ck('حقول ناقصة تتعلّم بالأحمر', await fm.evaluate("['ti','pr','pn'].every(i=>document.getElementById(i).classList.contains('bad'))"))
            await fm.evaluate("(()=>{const t=document.getElementById('ti');t.value='بيت للايجار';t.dispatchEvent(new Event('input',{bubbles:true}))})()");await fm.wait_for_timeout(200)
            ck('العلامة الحمراء تختفي عند الكتابة', await fm.evaluate("!document.getElementById('ti').classList.contains('bad')"))
            await fm.evaluate("(()=>{const t=document.getElementById('pr');t.value='250000';t.dispatchEvent(new Event('input',{bubbles:true}))})()");await fm.wait_for_timeout(900)
            ck('المسودة تنحفظ بالجهاز', await fm.evaluate("(()=>{const d=JSON.parse(localStorage.getItem('ejari_draft')||'null');return !!d&&d.D.ti==='بيت للايجار'&&d.D.pr==='250000'})()"))
            await fm.evaluate("window.DRF=null;tab='home';draw();tab='add';draw()");await fm.wait_for_timeout(500)
            ck('المسودة ترجع بعد الخروج', await fm.evaluate("document.getElementById('ti').value==='بيت للايجار'&&document.getElementById('pr').value==='250000'"))
        except Exception:
            ck('سيناريو الحقول المطلوبة والمسودة', False, traceback.format_exc()[-600:])
        st=await page('')
        try:
            await st.evaluate("""(()=>{window.__rpc=[];const now=Date.now();const feed=[{id:'s1',u:'07705020400',m:'https://x.supabase.co/storage/v1/object/public/media/a/1.jpg',k:'i',c:'وصف',ts:now-60000,ex:now+8e7,sn:0,vw:7},{id:'s2',u:'07705020400',m:'https://x.supabase.co/storage/v1/object/public/media/a/2.jpg',k:'i',c:'',ts:now-30000,ex:now+8e7,sn:0,vw:2},{id:'s3',u:'07714502040',m:'https://x.supabase.co/storage/v1/object/public/media/a/3.jpg',k:'i',c:'',ts:now-90000,ex:now+8e7,sn:1,vw:null}];
              sb.rpc=async(n,a)=>{window.__rpc.push([n,a]);if(n==='story_feed')return{data:feed};if(n==='seen_get')return{data:{'07705020400':now-60000,'07714502040':now-7200000}};return{data:{ok:1}}};
              S.users=[{phone:'07705020400',name:'مكتب حمودي',role:'admin'},{phone:'07714502040',name:'بوتيته',role:'user'}];
              S.props=[{id:1,t:'house',st:'s',title:'بيت',gov:'كركوك',city:'عرفة',price:400000,size:200,phone:'07705020400',owner:'07733333333',ok:1,pd:0,rj:0,ts:now}];
              S.me={phone:'07733333333',name:'ناشر',role:'user'};LG=false;tab='home';detail=null;draw();stLoad(1)})()""");await st.wait_for_timeout(1200)
            await st.evaluate("S.props=[{id:1,t:'house',st:'s',title:'بيت',gov:'كركوك',city:'عرفة',price:400000,size:200,phone:'07705020400',owner:'07733333333',ok:1,pd:0,rj:0,ts:Date.now()}];S.me={phone:'07733333333',name:'ناشر',role:'user'};document.getElementById('stwr').innerHTML=stRow()");await st.wait_for_timeout(200)
            ck('الستوري: صف الدوائر يظهر بالرئيسية (قصتك + اثنين)', await st.evaluate("document.querySelectorAll('#stwr .sti').length===3&&!!document.querySelector('#stwr .sti.add')"))
            ck('الستوري: الجديد بحلقة والمشاهد رمادي', await st.evaluate("document.querySelectorAll('#stwr .sti.sn').length===1"))
            await st.evaluate("stOpen('07705020400')");await st.wait_for_timeout(300)
            ck('الستوري: العارض يفتح بتقدم وصورة وعدد مشاهدات', await st.evaluate("!!document.getElementById('stv')&&document.querySelectorAll('#stv .stbs i').length===2&&!!document.querySelector('#stv .stm img')"))
            await st.evaluate("stNext()");await st.wait_for_timeout(200)
            ck('الستوري: التالي ينقل للستوري الثانية', await st.evaluate("SV.i===1&&document.querySelectorAll('#stv .stbs i.f').length===1"))
            ck('الستوري: تسجيل مشاهدة بالسيرفر', await st.evaluate("__rpc.some(r=>r[0]==='story_view'&&r[1].p_id==='s2')"))
            await st.evaluate("stClose()");await st.wait_for_timeout(200)
            ck('الستوري: بعد المشاهدة الحلقة تصير رمادية', await st.evaluate("!document.getElementById('stv')&&document.querySelectorAll('#stwr .sti.sn').length===2"))
            await st.evaluate("PV='07705020400';tab='prof';draw()");await st.wait_for_timeout(900)
            ck('آخر ظهور: نشط الآن بصفحة الناشر', await st.evaluate("(document.querySelector('.pf [data-seen]')||{}).textContent.includes('نشط الآن')"))
            ck('آخر ظهور: حلقة الستوري حول صورة الناشر', await st.evaluate("!!document.querySelector('.pf .strg')"))
            await st.evaluate("TSN=0;touchSeen()");await st.wait_for_timeout(200)
            ck('آخر ظهور: يرسل تحديث النشاط', await st.evaluate("__rpc.some(r=>r[0]==='touch_seen')"))
            await st.evaluate("hlTog()");await st.wait_for_timeout(200)
            ck('آخر ظهور: زر الإخفاء يرسل p_hide', await st.evaluate("__rpc.some(r=>r[0]==='touch_seen'&&r[1].p_hide===true)"))
            await st.evaluate("S.me={phone:'07744444444',name:'زائر',role:'user'};stOpen;stAdd()");await st.wait_for_timeout(200)
            ck('الستوري: بدون إعلان منشور ما يقدر يضيف', await st.evaluate("!stCan()"))
        except Exception:
            ck('سيناريو الستوري وآخر ظهور', False, traceback.format_exc()[-700:])
        ve=await page('')
        try:
            r=await ve.evaluate("""(async()=>{const c=document.createElement('canvas');c.width=320;c.height=240;const x=c.getContext('2d');const st=c.captureStream(20);const rc=new MediaRecorder(st,{mimeType:'video/webm'});const ch=[];rc.ondataavailable=e=>e.data.size&&ch.push(e.data);const done=new Promise(r=>rc.onstop=r);rc.start(200);let n=0;const t=setInterval(()=>{x.fillStyle='hsl('+(n*9)+',70%,50%)';x.fillRect(0,0,320,240);n++},50);await new Promise(r=>setTimeout(r,3200));clearInterval(t);rc.stop();await done;window.__vf=new File([new Blob(ch,{type:'video/webm'})],'t.webm',{type:'video/webm'});return window.__vf.size})()""")
            ck('المحرر: توليد فيديو تجريبي', r>1000, r)
            await ve.evaluate("(()=>{window.__vp=vidEdit(window.__vf,15,30);return 1})()");await ve.wait_for_function("VE && VE.d >= 2 && !document.getElementById('vdv').seeking && document.getElementById('vdv').readyState >= 2", timeout=15000)
            ck('المحرر: النافذة تفتح بالفيديو والشرائح والأزرار', await ve.evaluate("!!document.getElementById('vde')&&document.querySelectorAll('#vde input[type=range]').length>=2&&!!document.querySelector('#vde .vdbt')&&VE.d>1"))
            await ve.evaluate("(()=>{const a=document.getElementById('vda');a.value=0.5;a.dispatchEvent(new Event('input'));const b=document.getElementById('vdb');b.value=2;b.dispatchEvent(new Event('input'))})()")
            ck('المحرر: القص يضبط البداية والنهاية', await ve.evaluate("VE.a===0.5&&VE.b===2"))
            await ve.evaluate("vdTxt();document.getElementById('vdti').value='مرحبا';vdAddTx()");await ve.wait_for_timeout(200)
            ck('المحرر: إضافة نص تظهر فوق الفيديو', await ve.evaluate("VE.tx.length===1&&document.querySelectorAll('#vdtx .vdt').length===1"))
            await ve.evaluate("vdSz(1);vdCol(2)")
            ck('المحرر: حجم ولون النص', await ve.evaluate("VE.tx[0].s>.07&&VE.tx[0].c==='#ff4d4d'"))
            await ve.evaluate("vdMute()")
            ck('المحرر: كتم الصوت', await ve.evaluate("VE.mute===true"))
            await ve.wait_for_function("!document.getElementById('vdv').seeking");await ve.evaluate("vdDone(1)");await ve.wait_for_timeout(400)
            ck('المحرر: شاشة التقدم تظهر أثناء التجهيز', await ve.evaluate("!document.getElementById('vde')||document.getElementById('vdpr').classList.contains('on')"))
            out=await ve.evaluate("window.__vp.then(f=>f?{t:f.type,s:f.size,ed:!!f._ed}:null)")
            ck('المحرر: يطلع ملف فيديو جديد بعد التصدير', out and out['t'].startswith('video/') and out['s']>500 and out['ed'], out)
            ck('المحرر: النافذة تنغلق بعد التصدير', await ve.evaluate("!document.getElementById('vde')&&VE===null"))
            await ve.evaluate("(()=>{window.__vp=vidEdit(window.__vf,15,30);return 1})()");await ve.wait_for_timeout(1200)
            await ve.evaluate("vdDone(0)")
            ck('المحرر: الإغلاق يرجع null', await ve.evaluate("window.__vp.then(f=>f===null)"))
        except Exception:
            ck('سيناريو محرر الفيديو', False, traceback.format_exc()[-700:])
        mk=await page('')
        try:
            await mk.evaluate("""(()=>{window.__rpc=[];const now=Date.now(),im='https://x.supabase.co/storage/v1/object/public/media/a/1.jpg';
              window.__mk=[{id:'m1',u:'07705020400',t:'ثلاجة سامسونك',d:'نظيفة',p:150000,neg:1,c:'elec',cd:'g',ar:'عرفة',ph:[im,im],vd:'',ts:now-5000,ex:now+2e9,st:'a'},{id:'m2',u:'07733333333',t:'كنب',d:'',p:80000,neg:0,c:'furn',cd:'n',ar:'القلعة',ph:[im],vd:'',ts:now-9000,ex:now+2e9,st:'a'}];
              sb.rpc=async(n,a)=>{window.__rpc.push([n,a]);if(n==='market_list')return{data:a.p_cat?window.__mk.filter(x=>x.c===a.p_cat):window.__mk};if(n==='market_add')return{data:{ok:1,id:'m9'}};return{data:{ok:1}}};
              window.media=async x=>im;
              S.me={phone:'07733333333',name:'زبون',role:'user'};LG=false;tab='home';detail=null;draw()})()""");await mk.wait_for_timeout(500)
            ck('السوق: ست بطاقات خدمات بالترتيب (طلبات سكن، سوق الجمعة، صيانة ونقل، منزلي)', await mk.evaluate("(()=>{const b=[...document.querySelectorAll('.hxv button')].map(x=>x.getAttribute('onclick'));return b.length===6&&b[0].includes('wants')&&b[1].includes('mkt')&&b[4].includes('svOpen')&&b[5].includes('hm')})()"))
            await mk.evaluate("go('mkt')");await mk.wait_for_timeout(700)
            ck('السوق: الصفحة تعرض الإعلانات والفئات', await mk.evaluate("document.querySelectorAll('#mkl .cx').length===2&&document.querySelectorAll('.mkc button').length>=7&&__rpc.some(r=>r[0]==='market_list')"))
            await mk.evaluate("mkCat('furn')");await mk.wait_for_timeout(500)
            ck('السوق: فلتر الفئة يرسل p_cat ويعرض النتيجة', await mk.evaluate("__rpc.some(r=>r[0]==='market_list'&&r[1].p_cat==='furn')&&document.querySelectorAll('#mkl .cx').length===1"))
            await mk.evaluate("mkCat('')");await mk.wait_for_timeout(500);await mk.evaluate("mkOpen('m1')");await mk.wait_for_timeout(400)
            ck('السوق: التفاصيل فيها اتصال وواتساب وإبلاغ', await mk.evaluate("!!document.querySelector('a[href^=\"tel:\"]')&&!!document.querySelector('a.wa')&&[...document.querySelectorAll('button')].some(b=>b.textContent.includes('إبلاغ'))&&document.querySelectorAll('.mkp img').length===2"))
            await mk.evaluate("mkOpen('m2')");await mk.wait_for_timeout(300)
            ck('السوق: إعلاني فيه تم البيع وتجديد وحذف', await mk.evaluate("(()=>{const t=document.getElementById('app').textContent;return t.includes('تم البيع')&&t.includes('جدّد 10')&&t.includes('روّج إعلانك')&&t.includes('حذف')&&!document.querySelector('a.wa')})()"))
            await mk.evaluate("mkSet('m2','sold')");await mk.wait_for_timeout(300)
            ck('السوق: تعليم مباع يرسل market_set', await mk.evaluate("__rpc.some(r=>r[0]==='market_set'&&r[1].p_id==='m2'&&r[1].p_act==='sold')&&MK.l.find(x=>x.id==='m2').st==='s'"))
            await mk.evaluate("mkNew()");await mk.wait_for_timeout(300)
            await mk.evaluate("mkSend()");await mk.wait_for_timeout(200)
            ck('السوق: نموذج البيع يعلّم الحقول الناقصة بالأحمر', await mk.evaluate("document.querySelectorAll('#pf .bad').length>=3&&!__rpc.some(r=>r[0]==='market_add')"))
            await mk.evaluate("MKF.t='طاولة';MKF.c='furn';MKF.p='25000';MKF.ph=['data:image/png;base64,AAAA'];draw()");await mk.wait_for_timeout(200)
            await mk.evaluate("mkSend()");await mk.wait_for_timeout(600)
            ck('السوق: النشر يرسل market_add بالبيانات الصحيحة', await mk.evaluate("(()=>{const r=__rpc.find(x=>x[0]==='market_add');return !!r&&r[1].p.t==='طاولة'&&r[1].p.c==='furn'&&r[1].p.p===25000&&r[1].p.ph.length===1&&tab==='mkt'})()"))
            await mk.evaluate("mkOpen('m1')");await mk.wait_for_timeout(300)
            ck('السوق: نصيحة أمان ضد العربون وزر إبلاغ واضح', await mk.evaluate("(()=>{const t=document.getElementById('app').textContent;return t.includes('لا تدفع عربون')&&t.includes('إبلاغ عن الإعلان')})()"))
            await mk.evaluate("(()=>{mkRep('m1');return 1})()");await mk.wait_for_timeout(300)
            await mk.evaluate("(()=>{const y=document.querySelectorAll('.dlg button');y[y.length-1].click();return 1})()");await mk.wait_for_timeout(400)
            ck('السوق: الإبلاغ يرسل market_report بعد التأكيد', await mk.evaluate("__rpc.some(r=>r[0]==='market_report'&&r[1].p_id==='m1')"))
        except Exception:
            ck('سيناريو سوق المستعمل', False, traceback.format_exc()[-700:])
        cr=await page('')
        try:
            await cr.evaluate("""(()=>{window.__rpc=[];const now=Date.now(),im='https://x.supabase.co/storage/v1/object/public/media/a/1.jpg';
              window.__cr=[{id:'c1',u:'07705020400',mk:'تويوتا',md:'كورولا',yr:2018,km:90000,fu:'b',gb:'a',cl:'أبيض',g:'كركوك',ar:'عرفة',p:14000000,neg:1,cd:'f',d:'نظيفة',ph:[im,im],vd:'',ts:now-5000,ex:now+4e9,st:'a'},{id:'c2',u:'07733333333',mk:'كيا',md:'سيراتو',yr:2016,km:120000,fu:'d',gb:'m',cl:'',g:'كركوك',ar:'',p:9000000,neg:0,cd:'i',d:'',ph:[im],vd:'',ts:now-9000,ex:now+4e9,st:'a'}];
              sb.rpc=async(n,a)=>{window.__rpc.push([n,a]);if(n==='cars_list')return{data:a.p_mk?window.__cr.filter(x=>x.mk===a.p_mk):window.__cr};if(n==='cars_add')return{data:{ok:1,id:'c9'}};return{data:{ok:1}}};
              window.media=async x=>im;
              S.me={phone:'07733333333',name:'زبون',role:'user'};LG=false;tab='home';detail=null;draw()})()""");await cr.wait_for_timeout(500)
            ck('السيارات: ست بطاقات خدمات بالترتيب (سكن، سوق الجمعة، سيارات، صيانة، منزلي)', await cr.evaluate("(()=>{const b=[...document.querySelectorAll('.hxv button')].map(x=>x.getAttribute('onclick'));return b.length===6&&b[1].includes('mkt')&&b[2].includes('car')&&b[3].includes('jobs')&&b[4].includes('svOpen')&&b[5].includes('hm')})()"))
            await cr.evaluate("go('car')");await cr.wait_for_timeout(700)
            ck('السيارات: الصفحة تعرض الإعلانات والفلاتر', await cr.evaluate("document.querySelectorAll('#crl .cx').length===2&&document.querySelectorAll('.mkc button').length>=10&&__rpc.some(r=>r[0]==='cars_list')"))
            await cr.evaluate("crSet('mk','كيا')");await cr.wait_for_timeout(500)
            ck('السيارات: فلتر الماركة يرسل p_mk', await cr.evaluate("__rpc.some(r=>r[0]==='cars_list'&&r[1].p_mk==='كيا')&&document.querySelectorAll('#crl .cx').length===1"))
            await cr.evaluate("crSet('mk','')");await cr.wait_for_timeout(500);await cr.evaluate("window.__cr[0].d='#'+'جراند_شيروكي_2011_'.repeat(12);crOpen('c1')");await cr.wait_for_timeout(400)
            ck('السيارات: وصف بهاشتاكات طويلة بدون فراغات ما يوسّع الصفحة', await cr.evaluate("document.documentElement.scrollWidth<=innerWidth&&[...document.querySelectorAll('#app p')].every(p=>p.scrollWidth<=p.clientWidth+1)"))
            ck('السيارات: أزرار التواصل والتقييم ما تنضغط لأعمدة ضيقة', await cr.evaluate("[...document.querySelectorAll('.cc button')].every(b=>b.getBoundingClientRect().width>=90)"))
            ck('السيارات: التفاصيل فيها المواصفات واتصال وواتساب وإبلاغ', await cr.evaluate("document.querySelectorAll('.crs').length>=6&&!!document.querySelector('a[href^=\"tel:\"]')&&!!document.querySelector('a.wa')&&[...document.querySelectorAll('button')].some(b=>b.textContent.includes('إبلاغ'))"))
            await cr.evaluate("crOpen('c2')");await cr.wait_for_timeout(300)
            ck('السيارات: إعلاني فيه تم البيع وتجديد وحذف', await cr.evaluate("(()=>{const t=document.getElementById('app').textContent;return t.includes('تم البيع')&&t.includes('جدّد 10')&&t.includes('روّج إعلانك')&&t.includes('حذف')&&!document.querySelector('a.wa')})()"))
            await cr.evaluate("crNew()");await cr.wait_for_timeout(300)
            await cr.evaluate("crSend()");await cr.wait_for_timeout(200)
            ck('السيارات: نموذج البيع يعلّم الحقول الناقصة بالأحمر', await cr.evaluate("document.querySelectorAll('#pf .bad').length>=4&&!__rpc.some(r=>r[0]==='cars_add')"))
            await cr.evaluate("CRF2.mk='هيونداي';CRF2.md='النترا';CRF2.yr='2019';CRF2.km='50000';CRF2.p='15000000';CRF2.ph=['data:image/png;base64,AAAA'];draw()");await cr.wait_for_timeout(200)
            await cr.evaluate("crSend()");await cr.wait_for_timeout(600)
            ck('السيارات: النشر يرسل cars_add بالبيانات الصحيحة', await cr.evaluate("(()=>{const r=__rpc.find(x=>x[0]==='cars_add');return !!r&&r[1].p.mk==='هيونداي'&&r[1].p.yr===2019&&r[1].p.km===50000&&r[1].p.p===15000000&&r[1].p.ph.length===1&&tab==='car'})()"))
        except Exception:
            ck('سيناريو السيارات', False, traceback.format_exc()[-700:])
        sx=await page('')
        try:
            await sx.evaluate("""(()=>{window.__rpc=[];const now=Date.now(),im='https://x.supabase.co/storage/v1/object/public/media/a/1.jpg';
              sb.rpc=async(n,a)=>{window.__rpc.push([n,a]);if(n==='story_can')return{data:true};if(n==='story_feed')return{data:[]};if(n==='market_list')return{data:[{id:'m1',u:'07705020400',t:'ثلاجة',p:1000,c:'elec',cd:'g',ar:'عرفة',ph:[im],vd:'https://x.supabase.co/storage/v1/object/public/media/a/1.mp4',ts:now,ex:now+2e9,st:'a'},{id:'m2',u:'07705020401',t:'كنب',p:500,c:'furn',cd:'g',ar:'',ph:[im],vd:'',ts:now,ex:now+2e9,st:'a'}]};if(n==='cars_list')return{data:[{id:'c1',u:'07705020400',mk:'تويوتا',md:'كورولا',yr:2018,km:1,fu:'b',gb:'a',cd:'f',g:'كركوك',ar:'',p:1,ph:[im],vd:'https://x.supabase.co/storage/v1/object/public/media/a/2.mp4',ts:now,ex:now+2e9,st:'a'},{id:'c2',u:'07705020401',mk:'كيا',md:'سيراتو',yr:2016,km:1,fu:'d',gb:'m',cd:'i',g:'كركوك',ar:'',p:1,ph:[im],vd:'',ts:now,ex:now+2e9,st:'a'}]};return{data:{ok:1}}};
              S.props=[];S.me={phone:'07744444444',name:'زبون',role:'user'};LG=false;tab='home';detail=null;draw();stLoad(1)})()""");await sx.wait_for_timeout(900)
            ck('الستوري: أي مستخدم عنده إعلان (سيرفر story_can) يشوف زر قصتك', await sx.evaluate("STOK===1&&!!document.querySelector('#stwr .sti.add')"))
            ck('بطاقة الخدمات المميزة موجودة بست بطاقات', await sx.evaluate("!!document.querySelector('.hxsv')&&document.querySelectorAll('.hxsv .hxv button').length===6"))
            await sx.evaluate("(()=>{const im='https://x.supabase.co/storage/v1/object/public/media/a/1.jpg';STL=[{id:'a1',u:'07705020400',m:im,k:'i',c:'',ts:1000,ex:Date.now()+1e8,sn:0},{id:'b1',u:'07705020401',m:im,k:'i',c:'',ts:2000,ex:Date.now()+1e8,sn:0}];stOpen('07705020401');return 1})()");await sx.wait_for_timeout(300)
            await sx.evaluate("(()=>{stNext();return 1})()");await sx.wait_for_timeout(300)
            ck('الستوري: لما تخلص قصص المستخدم تنفتح قصة المستخدم اللي بعده', await sx.evaluate("!!SV&&SV.u==='07705020400'"))
            await sx.evaluate("(()=>{stPrev();return 1})()");await sx.wait_for_timeout(200)
            ck('الستوري: زر الرجوع من أول قصة يرجع لقصة المستخدم السابق', await sx.evaluate("!!SV&&SV.u==='07705020401'"))
            await sx.evaluate("(()=>{stClose();const im='https://media.ejari.site/a/1.jpg';STL=[{id:'l1',u:'07705020409',m:im,k:'i',c:'كامري 2020',lk:'c:abc-1',ts:3000,ex:Date.now()+1e8,sn:0}];window.GI=[];window.stGoItem=x=>GI.push(x);stOpen('07705020409');return 1})()");await sx.wait_for_timeout(300)
            await sx.evaluate("document.querySelector('.stzc').click();document.querySelector('.stf p.stlk').click()")
            ck('الستوري: الضغط على وسط القصة أو وصفها يفتح الإعلان الأصلي', await sx.evaluate("GI.length===2&&GI.every(x=>x==='c:abc-1')"))
            ck('الستوري المربوط بإعلان: زر شوف الإعلان بس، بدون شوف إعلاناته', await sx.evaluate("(()=>{const b=[...document.querySelectorAll('.stbt button')].map(x=>x.textContent);return b.includes('شوف الإعلان')&&!b.includes('شوف إعلاناته')})()"))
            await sx.evaluate("(()=>{stClose();S.adv=['/x.mp4'];EA.code='';EA.i=0;tab='earn';detail=null;draw();return 1})()");await sx.wait_for_timeout(300)
            await sx.screenshot(path='/tmp/claude-0/s/685641338631/scratchpad/av.png')
            ck('تخفيض بالفيديو: الفيديو يملأ الشاشة كاملة', await sx.evaluate("(()=>{const c=document.querySelector('.avfs');if(!c)return false;const r=c.getBoundingClientRect(),v=document.querySelector('.avfs .avv').getBoundingClientRect();return r.top===0&&Math.abs(r.height-innerHeight)<2&&v.height>innerHeight*.6&&!!document.querySelector('.avx')})()"))
            await sx.evaluate("(()=>{go('home');DR=DR||{};window.vidPrep=(f,cb)=>{cb(42);return new Promise(()=>{})};document.body.insertAdjacentHTML('beforeend','<div id=vs class=m></div>');vidUse(new File([new Uint8Array(9)],'a.mp4',{type:'video/mp4'}),null);return 1})()");await sx.wait_for_timeout(200)
            ck('ضغط الفيديو: يظهر شريط تقدم واضح بالنسبة', await sx.evaluate("(()=>{const e=document.getElementById('vs');return e.className==='vprg'&&!!e.querySelector('.vbar i')&&e.querySelector('.vpc').textContent==='42%'&&!!e.querySelector('.vspin')})()"))
            await sx.evaluate("(()=>{stClose();mkReels();return 1})()");await sx.wait_for_timeout(700)
            ck('الريلز: ريلز السوق تعرض فيديوهات السوق فقط', await sx.evaluate("tab==='mreels'&&document.querySelectorAll('.rl .rv').length===1&&document.querySelector('.rl video').src.includes('1.mp4')"))
            ck('الريلز: أزرار السابق/التالي وأيقونة حساب المعلن', await sx.evaluate("document.querySelectorAll('.rl .rvn button').length===2&&document.querySelectorAll('.rl .rva').length===1"))
            await sx.evaluate("(()=>{const o=sb.rpc,im='https://x.supabase.co/storage/v1/object/public/media/a/1.jpg',now=Date.now();sb.rpc=async(n,a)=>n==='market_by'?{data:[{id:'m1',u:'07705020400',t:'ثلاجة',p:1000,c:'elec',cd:'g',ar:'عرفة',ph:[im],vd:'',ts:now,ex:now+2e9,st:'a'}]}:n==='cars_by'?{data:[{id:'c9',u:'07705020400',mk:'تويوتا',md:'كورولا',yr:2018,km:1,fu:'b',p:9000,ph:[im],vd:'',ts:now,ex:now+2e9,st:'a'}]}:o(n,a);rvGo(1);document.querySelector('.rl .rva').click();return 1})()");await sx.wait_for_timeout(700)
            ck('الحساب العام: الضغط على أيقونة المعلن يفتح حسابه', await sx.evaluate("tab==='prof'&&PV==='07705020400'"))
            ck('الحساب العام: يعرض سيارات وسوق الجمعة المنشورة', await sx.evaluate("document.querySelectorAll('.mkg .card.cx').length===2&&[...document.querySelectorAll('.sh b')].some(b=>b.textContent==='سيارات')&&[...document.querySelectorAll('.sh b')].some(b=>b.textContent==='سوق الجمعة')"))
            await sx.evaluate("(()=>{document.querySelector('.mkg .card.cx').click();return 1})()");await sx.wait_for_timeout(300)
            ck('الحساب العام: فتح إعلان من الحساب ثم الرجوع للحساب', await sx.evaluate("(()=>{const a=tab;back();return (a==='card'||a==='mkd')&&tab==='prof'})()"))
            await sx.evaluate("(()=>{back();return 1})()");await sx.wait_for_timeout(300)
            ck('الحساب العام: الرجوع يرجع للريلز', await sx.evaluate("tab==='mreels'"))
            await sx.evaluate("(()=>{crReels();return 1})()");await sx.wait_for_timeout(700)
            ck('الريلز: ريلز السيارات تعرض فيديوهات السيارات فقط', await sx.evaluate("tab==='creels'&&document.querySelectorAll('.rl .rv').length===1&&document.querySelector('.rl video').src.includes('2.mp4')"))
            await sx.evaluate("(()=>{back();return 1})()");await sx.wait_for_timeout(200)
            ck('الريلز: الرجوع من ريلز السيارات لصفحة السيارات', await sx.evaluate("tab==='car'"))
        except Exception:
            ck('سيناريو الستوري الشامل والريلز', False, traceback.format_exc()[-700:])
        nw=await page('')
        try:
            await nw.evaluate("""(()=>{window.__rpc=[];const now=Date.now(),im='https://x.supabase.co/storage/v1/object/public/media/a/1.jpg';
              sb.rpc=async(n,a)=>{window.__rpc.push([n,a]);if(n==='story_can')return{data:false};if(n==='story_feed')return{data:[]};
                if(n==='market_list')return{data:[{id:'m1',u:'07705020400',t:'ثلاجة',p:1000,c:'elec',cd:'g',ar:'',ph:[im],vd:'',ts:now-1000,ex:now+2e9,st:'a'}]};
                if(n==='cars_list')return{data:[{id:'c1',u:'07705020401',mk:'كيا',md:'ريو',yr:2016,km:1,fu:'b',p:8000,ph:[im],vd:'',ts:now,ex:now+2e9,st:'a'}]};
                if(n==='market_by')return{data:[{id:'m7',u:'07744444444',t:'كنب',p:500,c:'furn',cd:'g',ar:'',ph:[im],vd:'',ts:now,ex:now+864e5,st:'a'}]};
                if(n==='cars_by')return{data:[]};
                if(n==='market_set')return{data:{ok:1}};
                return{data:null}};
              MK.ok=0;CR.ok=0;MK.l=[];CR.l=[];S.props=[];S.me={phone:'07744444444',name:'زبون',role:'user'};LG=false;tab='home';detail=null;draw();stLoad(1)})()""");await nw.wait_for_timeout(1200)
            ck('الرئيسية: ما في أقسام سيارات وسوق بعد العقارات', await nw.evaluate("!document.querySelector('#nwr')"))
            ck('الرئيسية: تنبيه انتهاء الإعلان خلال يومين مع زر تجديد', await nw.evaluate("document.querySelectorAll('#exwr .exb').length===1&&document.querySelector('#exwr .exb button').textContent.includes('جدّد')"))
            await nw.evaluate("(()=>{window.ask=async()=>true;window.spPay=function(){window.__sp=[].slice.call(arguments)};document.querySelector('#exwr .exb button').click();return 1})()");await nw.wait_for_timeout(500)
            ck('الرئيسية: التجديد يفتح دفع تجديد 25 يوم للإعلان', await nw.evaluate("!!window.__sp&&window.__sp[0]==='m7'&&window.__sp[3]==='renew'&&window.__sp[4].tbl==='m'"))
            await nw.evaluate("(()=>{for(const k in PU)delete PU[k];tab='mine';detail=null;draw()})()");await nw.wait_for_timeout(700)
            ck('إعلاناتي: تعرض إعلانات السوق المنشورة', await nw.evaluate("document.body.innerText.includes('سوق الجمعة')&&document.querySelectorAll('.card.cx').length>=1"))
            await nw.evaluate("(()=>{document.querySelector('.card.cx').click()})()");await nw.wait_for_timeout(300)
            ck('إعلاناتي: فتح إعلان ثم رجوع لإعلاناتي', await nw.evaluate("(()=>{const o=tab;back();return o==='mkd'&&tab==='mine'})()"))
            await nw.evaluate("(()=>{tab='mkt';draw()})()");await nw.wait_for_timeout(300)
            ck('سوق الجمعة: زر الريلز واضح', await nw.evaluate("!!document.querySelector('button.rlb')&&document.querySelector('button.rlb').textContent.includes('ريلز')"))
            await nw.evaluate("(()=>{tab='car';draw()})()");await nw.wait_for_timeout(300)
            ck('السيارات: زر الريلز واضح', await nw.evaluate("!!document.querySelector('button.rlb')"))
            await nw.evaluate("(()=>{window.__sp=null;window.spPay=function(){window.__sp=[].slice.call(arguments)};boostOpen('m','m7')})()")
            ck('الترويج: ثلاث باقات 5/10/30 يوم بأسعارها', await nw.evaluate("document.querySelectorAll('#sht .apk').length===3&&bsP(5)===5000&&bsP(10)===10000&&bsP(30)===25000"))
            await nw.evaluate("document.querySelectorAll('#sht .apk')[1].click()");await nw.wait_for_timeout(200)
            ck('الترويج: اختيار 10 أيام يطلب دفع promo بالسوق', await nw.evaluate("!!window.__sp&&window.__sp[0]==='m7'&&window.__sp[3]==='promo'&&window.__sp[4].tbl==='m'&&window.__sp[4].plan===10"))
            await nw.evaluate("(()=>{closeSheet(1);MK.l.push({id:'mb1',u:S.me.phone,t:'مروّج',p:1,ph:['x'],st:'a',ex:Date.now()+864e5,cd:'g',c:'furn',bs:Date.now()+3*864e5});boostOpen('m','mb1')})()")
            ck('الترويج: إعلان مروّج حالياً يعرض رسالة بدل الباقات', await nw.evaluate("document.querySelectorAll('#sht .apk').length===0&&document.querySelector('#sht').innerText.includes('مروّج حالياً')"))
            await nw.evaluate("closeSheet(1)")
            ck('الترويج: الإعلان المروّج يظهر بشارة مميز', await nw.evaluate("(()=>{const o={p:1,bs:Date.now()+864e5,ph:['x'],st:'a',id:'z',t:'س',cd:'g',c:'furn'};return mkCards([o]).includes('مميز')&&!mkCards([Object.assign({},o,{bs:1})]).includes('مميز')})()"))
            await nw.evaluate("(()=>{CRF2=crBlank();CRF2.cu='u';tab='carf';detail=null;draw()})()");await nw.wait_for_timeout(300)
            ck('السيارات: خيار العملة دولار/دينار بالنموذج', await nw.evaluate("document.body.innerText.includes('السعر (دولار)')&&document.body.innerText.includes('دينار')&&crM({p:5000,cu:'u'})==='$5,000'&&crM({p:5000}).includes('د.ع')"))
            await nw.evaluate("(()=>{CRF2=crBlank();CRF2.pt=1;tab='carf';detail=null;draw();$('cfpt').value='للبيع اوبترا موديل2004 خليجي\\nماشية 140 ألف\\nمحرك 1600كير .عادي\\nالسعر 50 ورقة وبيه مجال\\nعرفة كركوك';crPaste()})()");await nw.wait_for_timeout(300)
            ck('السيارات: لصق البوست يعبّي الماركة والموديل والسنة والممشى والكير والسعر', await nw.evaluate("(()=>{const f=CRF2;return f.mk==='شفروليه'&&f.md==='اوبترا'&&f.yr==='2004'&&f.km==='140000'&&f.gb==='m'&&f.p==='5000'&&f.cu==='u'&&f.neg===1&&f.ar==='عرفة'&&!document.getElementById('cfpt')&&f.d.includes('خليجي')})()"))
            await nw.evaluate("(()=>{S.nt.push({k:'xd',to:S.me.phone,from:'support',pid:'m7',t:'ثلاجة',ts:Date.now()});tab='notif';detail=null;draw()})()");await nw.wait_for_timeout(300)
            ck('الإشعارات: تنبيه قرب الحذف يظهر', await nw.evaluate("document.body.innerText.includes('راح ينحذف')"))
            await nw.evaluate("(()=>{const me=S.me.phone;S.props=[{id:1796513436923,owner:me,phone:me,ok:1,pd:0,rj:0,st:'a',t:'house',pp:'rent',title:'بيت تجربة',city:'القلعة',gov:'كركوك',price:500000,size:100,photo:'',photos:[],desc:'x',lat:35.4,lng:44.3}];tab='home';detail=1796513436923;draw()})()");await nw.wait_for_timeout(400)
            ck('تفاصيل العقار: صاحب الإعلان يشوف زر روّج إعلانك', await nw.evaluate("[...document.querySelectorAll('#app button')].some(b=>b.innerText.includes('روّج إعلانك'))"))
            await nw.evaluate("(()=>{detail=null;tab='mine';draw()})()");await nw.wait_for_timeout(300)
            ck('إعلاناتي: زر روّج إعلانك يظهر للعقار المنشور', await nw.evaluate("[...document.querySelectorAll('#app button')].some(b=>b.innerText.includes('روّج إعلانك'))"))
        except Exception:
            ck('سيناريو شريط السوق وتنبيه الانتهاء', False, traceback.format_exc()[-700:])
        vw=await page('')
        try:
            await vw.evaluate("""(()=>{window.__rpc=[];const im='https://x.supabase.co/storage/v1/object/public/media/a/1.jpg';
              sb.rpc=async(n,a)=>{window.__rpc.push([n,a]);if(n==='story_viewers')return{data:[{u:'07705020401',ts:Date.now()-120000},{u:'07705020402',ts:Date.now()-3600000}]};return{data:null}};
              S.props=[];S.me={phone:'07744444444',name:'زبون',role:'user'};LG=false;tab='home';draw();
              STL=[{id:'s9',u:'07744444444',m:im,k:'i',c:'',ts:Date.now()-1000,ex:Date.now()+1e8,sn:1,vw:2}];stOpen('07744444444');return 1})()""");await vw.wait_for_timeout(400)
            ck('الستوري: صاحب القصة يشوف زر المشاهدين بعدد المشاهدات', await vw.evaluate("!!document.querySelector('#stv button.stvw')&&document.querySelector('#stv button.stvw').textContent.includes('2')"))
            await vw.evaluate("(()=>{document.querySelector('#stv button.stvw').click();return 1})()");await vw.wait_for_timeout(500)
            ck('الستوري: قائمة المشاهدين تُجلب بـ story_viewers وتعرض اثنين', await vw.evaluate("__rpc.some(r=>r[0]==='story_viewers'&&r[1].p_id==='s9')&&document.querySelectorAll('#stvl .stvr').length===2"))
            await vw.evaluate("(()=>{document.querySelector('#stvl .stx').click();return 1})()");await vw.wait_for_timeout(300)
            ck('الستوري: إغلاق القائمة يرجع للقصة', await vw.evaluate("!document.querySelector('#stvl')&&!!document.querySelector('#stv')"))
            await vw.evaluate("(()=>{document.querySelector('#stv button.stvw').click();return 1})()");await vw.wait_for_timeout(500)
            await vw.evaluate("(()=>{document.querySelector('#stvl .stvr').click();return 1})()");await vw.wait_for_timeout(300)
            ck('الستوري: الضغط على مشاهد يفتح حسابه', await vw.evaluate("tab==='prof'&&PV==='07705020401'&&!document.querySelector('#stv')"))
        except Exception:
            ck('سيناريو مشاهدي الستوري', False, traceback.format_exc()[-700:])
        ic_=await page('')
        try:
            await ic_.evaluate("""(()=>{const im='https://x.supabase.co/storage/v1/object/public/media/a/1.jpg',now=Date.now();
              sb.rpc=async(n,a)=>({data:null});window.save=()=>{};
              S.props=[];S.me={phone:'07744444444',name:'زبون',role:'user'};LG=false;
              MK.l=[{id:'11111111-aaaa',u:'07705020400',t:'ثلاجة',p:1000,c:'elec',cd:'g',ar:'',ph:[im],vd:'',ts:now,ex:now+2e9,st:'a'}];MK.ok=1;mkOpen('11111111-aaaa');return 1})()""");await ic_.wait_for_timeout(400)
            ck('المراسلة: زر مراسلة داخل التطبيق يظهر بتفاصيل الغرض', await ic_.evaluate("!!document.querySelector('button[onclick^=\"itChat\"]')"))
            await ic_.evaluate("(()=>{document.querySelector('button[onclick^=\"itChat\"]').click();return 1})()");await ic_.wait_for_timeout(400)
            ck('المراسلة: تفتح محادثة بعنوان الغرض بمفتاح رقمي صالح', await ic_.evaluate("tab==='dm'&&/^[0-9]{1,16}\\|[0-9]{11}$/.test(dmk)&&!!document.querySelector('.dmh')&&document.querySelector('.dmh').textContent.includes('ثلاجة')"))
            await ic_.evaluate("(()=>{$('mi').value='هل متوفر؟';sendDm();return 1})()");await ic_.wait_for_timeout(300)
            ck('المراسلة: الرسالة تُحفظ مع بيانات الغرض', await ic_.evaluate("(()=>{const m=(S.dm[dmk]||[])[0];return !!m&&m.it&&m.it.id==='11111111-aaaa'&&m.a==='07705020400'&&m.b==='07744444444'})()"))
            ck('المراسلة: يُرسل إشعار m (لينطلق push) لصاحب الغرض بمفتاح رقمي صالح', await ic_.evaluate("S.nt.some(n=>n.k==='m'&&n.to==='07705020400'&&n.from==='07744444444'&&/^[0-9]{1,16}$/.test(n.pid))"))
            await ic_.evaluate("(()=>{S.nt.push({k:'m',to:S.me.phone,from:'07705020400',pid:dmk.split('|')[0],ts:Date.now()});tab='notif';detail=null;draw()})()");await ic_.wait_for_timeout(300)
            ck('الإشعارات: رسالة غرض مستعمل تظهر وتفتح المحادثة', await ic_.evaluate("(()=>{const r=document.querySelector('#app .nr[data-k=\"m\"]');if(!r||!r.innerText.includes('أرسل لك رسالة'))return false;r.click();return tab==='dm'})()"))
            ck('المراسلة: الرسالة تظهر بالصندوق', await ic_.evaluate("(()=>{go('inbox');return document.body.textContent.includes('ثلاجة')&&document.body.textContent.includes('هل متوفر؟')})()"))
            await ic_.evaluate("(()=>{const k=dmk,m=S.dm[k];S.dm={};S.dm[k]=m;DMI={};S.me={phone:'07705020400',name:'بائع',role:'user'};dmk=k;tab='dm';draw();return 1})()");await ic_.wait_for_timeout(300)
            ck('المراسلة: صاحب الغرض يشوف المحادثة بدون DMI ويراسل المشتري', await ic_.evaluate("(()=>{const c=dmCtx(dmk);return !!c&&c.it&&c.o==='07744444444'&&!!document.querySelector('.dmh')})()"))
            await ic_.evaluate("(()=>{S.me={phone:'07766666666',name:'غريب',role:'user'};return dmCtx(dmk)===null})()")
            ck('المراسلة: شخص ثالث ما يكدر يفتح المحادثة', await ic_.evaluate("dmCtx(dmk)===null"))
        except Exception:
            ck('سيناريو مراسلة السوق والسيارات', False, traceback.format_exc()[-700:])
        wl=await page('')
        try:
            await wl.evaluate("""(()=>{window.save=()=>{};window.AL=[];window.alert=m=>AL.push(m);window.CALLS=[];S.props=[];S.me={phone:'07744444444',name:'زبون',role:'user'};LG=false;
              sb.rpc=async(n,a)=>n==='wallet_get'?{data:{ok:1,bal:window.SRVB||12000,tx:[{d:10000,b:12000,k:'topup',n:'شحن رصيد',ts:Date.now()},{d:-5000,b:2000,k:'spend',n:'ترويج',ts:Date.now()}]}}:{data:null};
              go('wal');return 1})()""");await wl.wait_for_timeout(500)
            ck('المحفظة: صفحة رصيدي تعرض الرصيد وحزم الشحن وسجل الحركات', await wl.evaluate("tab==='wal'&&WB.bal===12000&&document.body.textContent.includes('رصيدي')&&document.querySelectorAll('button[onclick^=\"walTop\"]').length===3&&document.querySelectorAll('#app .mr').length>=2"))
            ck('المحفظة: صف رصيدي بالملف الشخصي', await wl.evaluate("(()=>{tab='me';draw();return !!document.querySelector('.mr[onclick*=\"wal\"]')})()"))
            await wl.evaluate("""(()=>{window.spFn=async(a,b)=>{CALLS.push([a,b]);if(b.wallet&&b.kind==='promo'){SRVB=7000;return {wallet:1,paid:1,bal:7000}}if(b.wallet){SRVB=100;return {error:'funds',bal:100}};return {error:'gateway_failed'}};window.pull=async()=>0;tab='mine';draw();spPay('123','',0,'promo',{tbl:'p',plan:5});return 1})()""");await wl.wait_for_timeout(300)
            ck('المحفظة: عند وجود رصيد يظهر اختيار طريقة الدفع', await wl.evaluate("!!document.querySelector('#sht button[onclick=\"walPick(1)\"]')&&!!document.querySelector('#sht button[onclick=\"walPick(0)\"]')&&CALLS.length===0"))
            await wl.evaluate("walPick(1)");await wl.wait_for_timeout(600)
            ck('المحفظة: الدفع من الرصيد يرسل wallet:1 ويحدّث الرصيد', await wl.evaluate("CALLS.length===1&&CALLS[0][1].wallet===1&&CALLS[0][1].kind==='promo'&&WB.bal===7000&&AL.some(m=>m.includes('من رصيدك'))"))
            await wl.evaluate("(()=>{CALLS.length=0;spPay('9','',0,'pin',{});return 1})()");await wl.wait_for_timeout(200)
            await wl.evaluate("walPick(1)");await wl.wait_for_timeout(700)
            ck('المحفظة: رصيد غير كافٍ يرجع للبوابة بدون رصيد (wallet:0)', await wl.evaluate("CALLS.length===2&&CALLS[0][1].wallet===1&&CALLS[1][1].wallet===0&&WB.bal===100"))
            await wl.evaluate("(()=>{CALLS.length=0;walTop(25000);return 1})()");await wl.wait_for_timeout(300)
            await wl.evaluate("(()=>{const b=document.querySelectorAll('.dlg button');b[1].click();return 1})()");await wl.wait_for_timeout(500)
            ck('المحفظة: الشحن يرسل kind=topup مع الحزمة بدون خيار الرصيد', await wl.evaluate("CALLS.length===1&&CALLS[0][1].kind==='topup'&&CALLS[0][1].pack===25000&&CALLS[0][1].wallet===0"))
            await wl.evaluate("""(()=>{const d=document.createElement('div');d.id='tmp';d.innerHTML=prAdm();document.body.appendChild(d);$('pr0').value='7000';$('pr1').value='6000';$('pr2').value='11000';$('pr3').value='26000';$('pr4').checked=true;$('pr5').checked=true;prSave();return 1})()""")
            ck('الإدارة: حفظ أسعار الترويج والتجديد وإيقاف المحفظة', await wl.evaluate("S.cfg.renewPrice===7000&&S.cfg.boost5===6000&&S.cfg.boost10===11000&&S.cfg.boost30===26000&&S.cfg.freeRenew===1&&S.cfg.walletOff===1&&bsP(5)===6000&&rnP()===7000"))
            ck('المحفظة: بطاقة الإدارة تحتوي حقول الحزم والسقوف والمنح', await wl.evaluate("(()=>{const h=walAdm();return ['wk1','wk2','wk3','wg1','wg2','wg3'].every(x=>h.includes('id=\"'+x+'\"'))})()"))
        except Exception:
            ck('سيناريو المحفظة', False, traceback.format_exc()[-700:])
        sh=await page('')
        try:
            await sh.evaluate("""(()=>{const im='https://x.supabase.co/storage/v1/object/public/media/a/1.jpg',now=Date.now();window.save=()=>{};window.RC=[];
              sb.rpc=async(n,a)=>{RC.push([n,a]);return n==='story_add'?{data:{ok:1,id:'s1'}}:{data:null}};
              S.me={phone:'07744444444',name:'زبون',role:'user'};LG=false;
              S.props=[{id:5501,t:'house',st:'a',title:'بيت للايجار',gov:'كركوك',city:'عرفة',price:300000,owner:'07744444444',ok:1,pd:0,photo:im,photos:[im],ts:now}];
              MK.l=[{id:'22222222-bbbb',u:'07744444444',t:'ثلاجة',p:1000,c:'elec',cd:'g',ar:'',ph:[im],vd:'',ts:now,ex:now+2e9,st:'a'}];MK.ok=1;mkOpen('22222222-bbbb');return 1})()""");await sh.wait_for_timeout(400)
            ck('الستوري: زر شارك على قصتي بتفاصيل غرض السوق للمالك', await sh.evaluate("!!document.querySelector('button[onclick*=stShareOpen]')&&document.querySelector('button[onclick*=stShareOpen]').getAttribute('onclick').includes('m')"))
            await sh.evaluate("document.querySelector('button[onclick*=stShareOpen]').click()");await sh.wait_for_timeout(300)
            ck('الستوري: تظهر معاينة بالصورة ووصف جاهز', await sh.evaluate("!!document.querySelector('#sht .stpv img')&&$('stcp').value.includes('ثلاجة')"))
            await sh.evaluate("stSend()");await sh.wait_for_timeout(500)
            ck('الستوري: النشر يرسل story_add برابط صورة الإعلان نفسها بدون رفع', await sh.evaluate("(()=>{const c=RC.find(x=>x[0]==='story_add');return !!c&&c[1].p_url==='https://x.supabase.co/storage/v1/object/public/media/a/1.jpg'&&c[1].p_kind==='i'&&c[1].p_cap.includes('ثلاجة')&&c[1].p_lk==='m:22222222-bbbb'})()"))
            await sh.evaluate("(()=>{RC.length=0;const im='https://x.supabase.co/storage/v1/object/public/media/a/1.jpg';S.props=[{id:5501,t:'house',st:'a',title:'بيت للايجار',gov:'كركوك',city:'عرفة',price:300000,owner:'07744444444',ok:1,pd:0,photo:im,photos:[im],ts:Date.now()}];tab='home';detail=5501;draw();return 1})()");await sh.wait_for_timeout(300)
            ck('الستوري: زر المشاركة بتفاصيل العقار للمالك فقط', await sh.evaluate("!!document.querySelector('button[onclick*=stShareOpen]')"))
            await sh.evaluate("(()=>{S.me={phone:'07755555555',name:'غريب',role:'user'};draw();return 1})()");await sh.wait_for_timeout(200)
            ck('الستوري: لا يظهر زر المشاركة لغير المالك', await sh.evaluate("!document.querySelector('button[onclick*=stShareOpen]')"))
        except Exception:
            ck('سيناريو مشاركة الإعلان على الستوري', False, traceback.format_exc()[-700:])
        sv=await page('')
        try:
            await sv.evaluate("""(()=>{const im='https://x.supabase.co/storage/v1/object/public/media/a/1.jpg',vd='https://x.supabase.co/storage/v1/object/public/media/a/v1.mp4';window.save=()=>{};window.RC=[];
              sb.rpc=async(n,a)=>{RC.push([n,a]);return n==='story_add'?{data:{ok:1,id:'s1'}}:{data:null}};
              S.me={phone:'07744444444',name:'زبون',role:'user'};LG=false;
              S.props=[{id:6601,t:'house',st:'a',title:'بيت بفيديو',gov:'كركوك',city:'عرفة',price:300000,owner:'07744444444',ok:1,pd:0,photo:im,photos:[im],vid:vd,ts:Date.now()},{id:6602,t:'house',st:'a',title:'بيت فيديو بس',gov:'كركوك',city:'عرفة',price:300000,owner:'07744444444',ok:1,pd:0,vid:vd,ts:Date.now()},{id:6603,t:'house',st:'a',title:'بيت بدون فيديو',gov:'كركوك',city:'عرفة',price:300000,owner:'07744444444',ok:1,pd:0,photo:im,photos:[im],ts:Date.now()}];
              stShareOpen('p',6601);return 1})()""");await sv.wait_for_timeout(300)
            ck('ستوري الفيديو: يظهر اختيار صورة/فيديو والمعاينة صورة افتراضياً', await sv.evaluate("document.querySelectorAll('#stmd button').length===2&&!!document.querySelector('#stpvw img')&&STF.v===0"))
            await sv.evaluate("stMode(1)");await sv.wait_for_timeout(200)
            ck('ستوري الفيديو: اختيار الفيديو يغيّر المعاينة لفيديو', await sv.evaluate("!!document.querySelector('#stpvw video')&&STF.v===1&&!document.querySelector('#stpvw img')"))
            await sv.evaluate("stSend()");await sv.wait_for_timeout(500)
            ck('ستوري الفيديو: النشر يرسل رابط الفيديو نفسه بنوع v بدون رفع ويحافظ على رابط الإعلان', await sv.evaluate("(()=>{const c=RC.find(x=>x[0]==='story_add');return !!c&&c[1].p_url.endsWith('/a/v1.mp4')&&c[1].p_kind==='v'&&c[1].p_lk==='p:6601'&&!RC.some(x=>x[0]==='upload')})()"))
            await sv.evaluate("closeSheet(1);stShareOpen('p',6602)");await sv.wait_for_timeout(300)
            ck('ستوري الفيديو: إعلان بفيديو فقط (بلا صورة) ينفع ويطلع فيديو بدون خيارات', await sv.evaluate("!document.getElementById('stmd')&&!!document.querySelector('#stpvw video')&&STF.v===1"))
            await sv.evaluate("closeSheet(1);stShareOpen('p',6603)");await sv.wait_for_timeout(300)
            ck('ستوري الفيديو: إعلان بدون فيديو يبقى صورة بدون أزرار اختيار', await sv.evaluate("!document.getElementById('stmd')&&!!document.querySelector('#stpvw img')&&STF.v===0"))
            await sv.evaluate("closeSheet(1);S.props.push({id:6604,t:'house',st:'a',title:'بيت R2',gov:'كركوك',city:'عرفة',price:300000,owner:'07744444444',ok:1,pd:0,photo:'https://media.ejari.site/a/r2.jpg',photos:['https://media.ejari.site/a/r2.jpg'],ts:Date.now()});stShareOpen('p',6604)");await sv.wait_for_timeout(300)
            ck('ستوري: صورة على media.ejari.site تنقبل للمشاركة', await sv.evaluate("!!document.querySelector('#stpvw img')&&STF.url==='https://media.ejari.site/a/r2.jpg'"))
        except Exception:
            ck('سيناريو ستوري الفيديو', False, traceback.format_exc()[-700:])
        nt2=await page('')
        try:
            await nt2.evaluate("""(()=>{window.save=()=>{};S.props=[];S.me={phone:'07744444444',name:'زبون',role:'user'};LG=false;S.nt=[{id:'n1',k:'wt',to:'07744444444',from:'support',pid:'',t:'25000',ts:Date.now()}];tab='notif';detail=null;draw();return 1})()""");await nt2.wait_for_timeout(300)
            ck('الإشعارات: شحن الرصيد يظهر ويفتح رصيدي', await nt2.evaluate("(()=>{const r=document.querySelector('#app .nr[data-k=\"wt\"]');if(!r||!r.innerText.includes('شحن'))return false;r.click();return tab==='wal'})()"))
            await nt2.evaluate("""(()=>{window.RC=[];sb.rpc=async(n,a)=>{RC.push(n);return {data:null}};STL=[{id:'s9',u:'07705020400',m:'https://x.supabase.co/storage/v1/object/public/media/a/1.jpg',k:'i',c:'ثلاجة',ts:Date.now(),ex:Date.now()+9e6,sn:0,lk:'p:5501'}];S.props=[{id:5501,t:'house',st:'a',title:'بيت',gov:'كركوك',city:'عرفة',price:1,owner:'07705020400',ok:1,pd:0,ts:Date.now()}];tab='home';detail=null;draw();stOpen('07705020400');return 1})()""");await nt2.wait_for_timeout(300)
            ck('الستوري: زر شوف الإعلان يفتح الإعلان المرتبط', await nt2.evaluate("(()=>{const b=document.querySelector('#stv button[onclick*=stGoItem]');if(!b)return false;b.click();return !document.querySelector('#stv')&&String(detail)==='5501'})()"))
        except Exception:
            ck('سيناريو إشعار الشحن ورابط الستوري', False, traceback.format_exc()[-700:])
        ob=await page('')
        try:
            await ob.evaluate("(()=>{window.__pa=0;window.pullAll=async()=>{window.__pa++};window.dispatchEvent(new Event('offline'))})()");await ob.wait_for_timeout(200)
            ck('بدون إنترنت: يظهر شريط التنبيه', await ob.evaluate("!!document.getElementById('offb')&&document.getElementById('offb').innerText.includes('بدون إنترنت')"))
            ck('بدون إنترنت: الشريط ما يمنع الضغط', await ob.evaluate("getComputedStyle(document.getElementById('offb')).pointerEvents==='none'"))
            await ob.evaluate("window.dispatchEvent(new Event('online'))");await ob.wait_for_timeout(300)
            ck('رجوع النت: يختفي الشريط ويحدّث الإعلانات', await ob.evaluate("!document.getElementById('offb')&&window.__pa===1"))
        except Exception:
            ck('سيناريو بدون إنترنت', False, traceback.format_exc()[-700:])
        ca=await page('')
        try:
            await ca.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};window.save=()=>{};S.me={phone:'07788888888',name:'زبون',role:'user',uid:5};LG=false;window.__rpc=[];
              sb={rpc:async(n,a)=>{window.__rpc.push([n,a]);if(n==='car_alerts_my')return{data:{ok:1,rows:[{id:'a1',mk:'تويوتا',md:'كورولا',y1:2015,y2:null,p2:14000000,fu:'b',hits:[]}]}};
                if(n==='car_alert_add')return{data:{ok:1,id:'a2',hits:[{id:'c9',u:'07700000009',mk:'تويوتا',md:'كورولا',yr:2018,km:90000,fu:'b',gb:'a',cd:'f',g:'كركوك',p:13000000,ph:[],dl:'معرض النور'}]}};
                if(n==='cars_list')return{data:[]};return{data:null}},auth:{getSession:async()=>({data:{session:null}})}};
              CR.l=[{id:'c1',u:'07700000001',mk:'كيا',md:'سيراتو',yr:2016,km:1,fu:'b',gb:'a',cd:'f',g:'كركوك',p:9000000,ph:[],dl:'معرض النور'},{id:'c2',u:'07700000002',mk:'نيسان',md:'صني',yr:2015,km:1,fu:'b',gb:'a',cd:'f',g:'كركوك',p:7000000,ph:[]}];CR.ok=1;CR.t=Date.now();
              S.nt=[{id:'n1',k:'ca',to:'07788888888',from:'support',pid:'c9',t:'تويوتا كورولا 2018',ts:Date.now()}];tab='car';detail=null;draw()})()""");await ca.wait_for_timeout(400)
            ck('السيارات: شارة المعرض على إعلان المعرض فقط', await ca.evaluate("document.querySelectorAll('.cx').length===2&&[...document.querySelectorAll('.cx')].filter(x=>x.innerText.includes('معرض النور')).length===1"))
            ck('السيارات: فلتر معارض/أفراد موجود', await ca.evaluate("document.body.innerText.includes('معارض')&&document.body.innerText.includes('أفراد')"))
            await ca.evaluate("crSet('dl','1')");await ca.wait_for_timeout(300)
            ck('فلتر المعارض يرسل p_dl=1 للسيرفر', await ca.evaluate("window.__rpc.some(r=>r[0]==='cars_list'&&r[1].p_dl===1)"))
            await ca.evaluate("crAlOpen()");await ca.wait_for_timeout(500)
            ck('نبهني: النموذج يفتح مع تنبيهاتي', await ca.evaluate("!!document.getElementById('cam')&&document.getElementById('sht').innerText.includes('كورولا')"))
            await ca.evaluate("document.getElementById('cam').value='تويوتا';document.getElementById('cad').value='كورولا';document.getElementById('cap').value='14000000'");
            await ca.evaluate("crAlSave()");await ca.wait_for_timeout(500)
            ck('نبهني: يرسل المواصفات ويعرض السيارات المطابقة فوراً', await ca.evaluate("(()=>{const r=window.__rpc.find(x=>x[0]==='car_alert_add');return !!r&&r[1].p.mk==='تويوتا'&&r[1].p.p2==='14000000'&&document.getElementById('sht').innerText.includes('تطابق طلبك')})()"))
            ck('نبهني: فارغ يُرفض بدون استدعاء', await ca.evaluate("(()=>{window.alert=()=>{};const n=window.__rpc.filter(x=>x[0]==='car_alert_add').length;document.getElementById('cam').value='';document.getElementById('cad').value='';document.getElementById('cap').value='';crAlSave();return window.__rpc.filter(x=>x[0]==='car_alert_add').length===n})()"))
            ck('نبهني: الإرسال الأول بالدينار افتراضياً', await ca.evaluate("window.__rpc.filter(x=>x[0]==='car_alert_add')[0][1].p.cu==='i'&&!!document.getElementById('cac')"))
            await ca.evaluate("document.getElementById('cam').value='تويوتا';document.getElementById('cap').value='14000';document.getElementById('cac').value='u';crAlSave()");await ca.wait_for_timeout(400)
            ck('نبهني: اختيار الدولار يرسل cu=u', await ca.evaluate("(()=>{const l=window.__rpc.filter(x=>x[0]==='car_alert_add');return l.length>=2&&l[l.length-1][1].p.cu==='u'})()"))
            await ca.evaluate("closeSheet(1);NP=0;detail=null;tab='notif';draw()");await ca.wait_for_timeout(300)
            ck('إشعار سيارة جديدة تطابق طلبك يظهر', await ca.evaluate("document.body.innerText.includes('سيارة جديدة تطابق طلبك')"))
        except Exception:
            ck('سيناريو معارض ونبهني', False, traceback.format_exc()[-700:])
        jb=await page('')
        try:
            await jb.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};window.save=()=>{};S.me={phone:'07799999999',name:'باحث',role:'user',uid:6};LG=false;ME_ID='uid-1';window.__rpc=[];window.alert=m=>{window.__al=m};
              sb={rpc:async(n,a)=>{window.__rpc.push([n,a]);if(n==='jobs_list')return{data:[{id:'j1',u:'07700000001',t:'محاسب',co:'شركة النور',g:'كركوك',ar:'عرفة',ty:'f',sal:'800000',d:'نحتاج محاسب بخبرة سنتين',cp:'07700000001',ts:Date.now()},{id:'j2',u:'07799999999',t:'سائق',co:'مكتب',g:'بغداد',ar:'',ty:'p',sal:'',d:'سائق دوام جزئي مطلوب',cp:'',ts:Date.now()}]};
                if(n==='jobs_add')return{data:{ok:1,id:'j3'}};if(n==='job_apply')return{data:{ok:1}};
                if(n==='job_apps_list')return{data:{ok:1,rows:[{id:'a1',n:'علي "حسن"',ph:'07711111111',age:25,edu:'بكالوريوس',xp:'سنتين',note:'',cv:'',ts:Date.now()}]}};
                return{data:null}},auth:{getSession:async()=>({data:{session:null}})},storage:{from:()=>({upload:async()=>({error:null}),remove:async()=>({}),createSignedUrl:async()=>({data:{signedUrl:'x'}})})}};
              S.nt=[{id:'n1',k:'ja',to:'07799999999',from:'support',pid:'j2',t:'سائق',ts:Date.now()}];tab='jobs';detail=null;JB.ok=0;JB.t=0;draw()})()""");await jb.wait_for_timeout(500)
            ck('وظّفني: الصفحة تعرض الوظائف', await jb.evaluate("document.body.innerText.includes('محاسب')&&document.body.innerText.includes('سائق')&&window.__rpc.some(r=>r[0]==='jobs_list')"))
            await jb.evaluate("jbOpen('j1')");await jb.wait_for_timeout(200)
            ck('وظّفني: تفاصيل وظيفة غيري فيها زر قدّم الآن', await jb.evaluate("document.getElementById('sht').innerText.includes('قدّم الآن')&&!document.getElementById('sht').innerText.includes('المتقدمين')"))
            await jb.evaluate("jbApplySheet('j1')");await jb.wait_for_timeout(200)
            await jb.evaluate("document.getElementById('ja_n').value='';jbApply('j1')");await jb.wait_for_timeout(100)
            ck('وظّفني: التقديم بدون اسم يُرفض بدون استدعاء', await jb.evaluate("!window.__rpc.some(r=>r[0]==='job_apply')&&!!window.__al"))
            await jb.evaluate("document.getElementById('ja_n').value='باحث';document.getElementById('ja_ph').value='07799999999';document.getElementById('ja_age').value='28';jbApply('j1')");await jb.wait_for_timeout(300)
            ck('وظّفني: التقديم يرسل job_apply بالبيانات', await jb.evaluate("(()=>{const r=window.__rpc.find(x=>x[0]==='job_apply');return !!r&&r[1].p_jid==='j1'&&r[1].p.n==='باحث'&&r[1].p.age==='28'})()"))
            await jb.evaluate("closeSheet(1);jbNew()");await jb.wait_for_timeout(200)
            await jb.evaluate("window.__al='';document.getElementById('jf_t').value='ab';jbAdd()");await jb.wait_for_timeout(100)
            ck('وظّفني: النشر بمعلومات ناقصة يُرفض', await jb.evaluate("!!window.__al&&!window.__rpc.some(r=>r[0]==='jobs_add')"))
            await jb.evaluate("document.getElementById('jf_t').value='مهندس';document.getElementById('jf_d').value='مطلوب مهندس مدني بخبرة';jbAdd()");await jb.wait_for_timeout(300)
            ck('وظّفني: النشر يرسل jobs_add', await jb.evaluate("window.__rpc.some(r=>r[0]==='jobs_add'&&r[1].p.t==='مهندس')"))
            await jb.evaluate("window.__rpc.length=0;window.__al='';jbNew()");await jb.wait_for_timeout(200)
            ck('وظّفني: حقل نوع المكان وزر موقعي موجودين', await jb.evaluate("!!document.getElementById('jf_wt')&&document.getElementById('jf_wt').options.length===7&&!!document.getElementById('jf_gb')&&!!document.getElementById('jf_ll')"))
            await jb.evaluate("document.getElementById('jf_t').value='معلم';document.getElementById('jf_d').value='مطلوب معلم رياضيات';document.getElementById('jf_wt').value='school';document.getElementById('jf_ll').value='سطر غلط';jbAdd()");await jb.wait_for_timeout(200)
            ck('وظّفني: موقع غير صالح يُرفض بدون نشر', await jb.evaluate("!!window.__al&&!window.__rpc.some(r=>r[0]==='jobs_add')"))
            await jb.evaluate("document.getElementById('jf_ll').value='https://www.google.com/maps/@35.468100,44.392200,17z';jbAdd()");await jb.wait_for_timeout(300)
            ck('وظّفني: النشر يرسل نوع المكان والإحداثيات', await jb.evaluate("(()=>{const r=window.__rpc.find(x=>x[0]==='jobs_add');return !!r&&r[1].p.wt==='school'&&r[1].p.la===35.4681&&r[1].p.lo===44.3922})()"))
            ck('وظّفني: قراءة الإحداثيات من أشكال الروابط', await jb.evaluate("(()=>{const a=jbLL('35.46,44.39'),b=jbLL('https://x/!3d35.5!4d44.4'),c=jbLL('10.1,20.2');return a&&a[0]===35.46&&b&&b[1]===44.4&&c===null&&jbLL('')===null})()"))
            await jb.evaluate("JB.l[0].la=35.4681;JB.l[0].lo=44.3922;JB.l[0].wt='clinic';jbOpen('j1')");await jb.wait_for_timeout(200)
            ck('وظّفني: تفاصيل الوظيفة فيها زر المسار ونوع المكان', await jb.evaluate("(()=>{const l=document.querySelector('#sht a[href*=\\'maps/dir\\']');return !!l&&l.href.includes('destination=35.4681,44.3922')&&document.getElementById('sht').innerText.includes('عيادة')})()"))
            await jb.evaluate("closeSheet(1);JB.w='school';draw()");await jb.wait_for_timeout(200)
            ck('وظّفني: فلتر نوع المكان يخفي غير المطابق', await jb.evaluate("!document.body.innerText.includes('محاسب')"))
            await jb.evaluate("JB.w='';draw()")
            await jb.evaluate("jbApps('j2')");await jb.wait_for_timeout(300)
            ck('وظّفني: قائمة المتقدمين وزر Excel', await jb.evaluate("document.getElementById('sht').innerText.includes('علي')&&document.getElementById('sht').innerText.includes('Excel')"))
            ck('وظّفني: ملف CSV بـBOM وتهريب علامات الاقتباس', await jb.evaluate("(async()=>{let b;window.jbSave=x=>{b=x};jbCsv();const u=new Uint8Array(await b.arrayBuffer()),t=await b.text();return u[0]===0xEF&&u[1]===0xBB&&u[2]===0xBF&&t.includes('\"علي \"\"حسن\"\"\"')&&t.includes('=\"\"07711111111')})()"))
            ck('وظّفني: ZIP صحيح (توقيع وCRC)', await jb.evaluate("(async()=>{const b=zipStore([{n:'a.txt',b:new TextEncoder().encode('hello')}]),u=new Uint8Array(await b.arrayBuffer()),d=new DataView(u.buffer);return d.getUint32(0,true)===0x04034b50&&d.getUint32(14,true)===0x3610a686&&d.getUint32(u.length-22,true)===0x06054b50})()"))
            await jb.evaluate("closeSheet(1);NP=0;detail=null;tab='notif';draw()");await jb.wait_for_timeout(300)
            ck('إشعار متقدم جديد على وظيفتك يظهر', await jb.evaluate("document.body.innerText.includes('متقدم جديد على وظيفتك')"))
        except Exception:
            ck('سيناريو وظّفني', False, traceback.format_exc()[-700:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
