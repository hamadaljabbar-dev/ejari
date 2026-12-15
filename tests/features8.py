"""SwiftPayIQ payment flow (client side)"""
import os, subprocess, sys, time, traceback, asyncio, shutil
from _browser import CHROME
from playwright.async_api import async_playwright
DIST=sys.argv[1]; PORT=sys.argv[2]; B=f'http://127.0.0.1:{PORT}/'
D=os.path.dirname(os.path.abspath(__file__))
MOCK=open(D+'/../tools/mock_supabase.js',encoding='utf-8').read()+'\n'+open(D+'/mock_ext.js',encoding='utf-8').read()
PDFLIB=''
R=[];ERR=[]
def ck(n,ok,d=''):
    R.append(bool(ok));print(('PASS ' if ok else 'FAIL ')+n+(f' -- {d}' if d and not ok else ''),flush=True)
async def main():
    srv=subprocess.Popen(['python3','-m','http.server',PORT,'--bind','127.0.0.1'],cwd=DIST,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);time.sleep(1)
    async with async_playwright() as p:
        br=await p.chromium.launch(executable_path=CHROME,args=['--no-sandbox'])
        ctx=await br.new_context(viewport={'width':390,'height':844},service_workers='block',accept_downloads=True)
        async def rsb(r):
            u=r.request.url
            if 'pdf-lib' in u: await r.fulfill(status=200,content_type='application/javascript',body=PDFLIB)
            elif 'supabase' in u: await r.fulfill(status=200,content_type='application/javascript',body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb);await ctx.route('**/fonts.g*/**',lambda r:r.abort());await ctx.route('**/unpkg.com/**',lambda r:r.abort())
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        u=await ctx.new_page();u.on('pageerror',lambda e:ERR.append(str(e)))
        await u.goto(B);await u.wait_for_timeout(900)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await u.reload();await u.wait_for_timeout(1000);await u.evaluate("WOFF=1")
        W=lambda ms=500:u.wait_for_timeout(ms)
        try:
            await u.evaluate("""(()=>{S.me={phone:'07799999999',role:'user',name:'مالك'};window.alert=m=>{window.__al=m};window.__ask=null;window.ask=async q=>{window.__ask=q;return window.__askR!==false};
              window.SPR={};window.spFn=async(a,b)=>{(window.SPC=window.SPC||[]).push([a,b]);return typeof SPR[a]==='function'?SPR[a](b):(SPR[a]||{error:'net'})};
              S.props=[{id:5551,t:'house',st:'a',title:'بيت مدفوع؟',gov:'كركوك',city:'عرفة',price:1,owner:'07799999999',ok:0,pd:1,rj:0,pay:'due',ts:Date.now()},{id:5552,t:'house',st:'a',title:'بيت عادي',gov:'كركوك',city:'عرفة',price:1,owner:'07799999999',ok:0,pd:1,rj:0,ts:Date.now()}];tab='mine';detail=null;draw()})()""");await W(500)
            t=await u.evaluate("document.body.innerText")
            ck('إعلاناتي: بانتظار الدفع + زر الدفع', 'بانتظار الدفع' in t and 'ادفع لإكمال النشر' in t, t[:300])
            ck('زر الدفع بس للإعلان غير المدفوع', await u.evaluate("document.querySelectorAll('button[onclick*=spPay]').length==1"))
            await u.evaluate("SPR.init={error:'gateway_failed'};window.__al=''");await u.evaluate("spPay(5551)");await W(300)
            ck('فشل البوابة يطلع رسالة واضحة', await u.evaluate("__al.includes('تعذر فتح بوابة الدفع')"))
            await u.evaluate("SPR.init={error:'rate'};window.__al=''");await u.evaluate("spPay(5551)");await W(300)
            ck('حد المحاولات', await u.evaluate("__al.includes('محاولات دفع كثيرة')"))
            await u.evaluate("SPR.init={url:location.pathname+'#pay',ref:'SPX1',amount:5000};localStorage.removeItem('ejari_sp')");await u.evaluate("spPay(5551)");await W(400)
            ck('ينقل لرابط الدفع ويحفظ المرجع', await u.evaluate("location.hash=='#pay'&&JSON.parse(localStorage.getItem('ejari_sp')).ref=='SPX1'&&SPC.some(c=>c[0]=='init'&&c[1].pid=='5551')"))
            await u.evaluate("SPR.status={paid:true,st:'مدفوع'};window.pull=async()=>1;window.__al=''");await u.evaluate("spCheck(0)");await W(400)
            ck('الرجوع بعد الدفع: رسالة نجاح ويمسح المرجع', await u.evaluate("__al.includes('تم استلام الدفع')&&!localStorage.getItem('ejari_sp')&&tab=='mine'"))
            await u.evaluate("localStorage.setItem('ejari_sp',JSON.stringify({ref:'SPX2',pid:5551,ts:Date.now()}));SPR.status={paid:false,st:'بالانتظار'};window.__al=''");await u.evaluate("spCheck(1)");await W(300)
            ck('دفع غير مكتمل: يبقى المرجع بدون إزعاج', await u.evaluate("!!localStorage.getItem('ejari_sp')&&__al==''"))
            await u.evaluate("localStorage.setItem('ejari_sp',JSON.stringify({ref:'SPX3',pid:5551,ts:Date.now()-4*36e5}))");await u.evaluate("spCheck(1)");await W(300)
            ck('مرجع قديم ينمسح', await u.evaluate("!localStorage.getItem('ejari_sp')"))
            # staff review
            await u.evaluate("S.me={phone:'07700000009',role:'admin',name:'مدير'};window.__askR=false;window.__ask=null;S.nt=[];S.props=[{id:5551,t:'house',st:'a',title:'x',owner:'07799999999',ok:0,pd:1,rj:0,pay:'due'},{id:5552,t:'house',st:'a',title:'y',owner:'07799999999',ok:0,pd:1,rj:0}]");await u.evaluate("approve(5551)");await W(300)
            ck('الموافقة على غير المدفوع تطلب تأكيد', await u.evaluate("(__ask||'').includes('ما مدفوع')&&S.props.find(p=>p.id==5551).ok==0"))
            await u.evaluate("window.__ask=null");await u.evaluate("approve(5552)");await W(300)
            ck('الإعلان العادي ينشر بدون تأكيد', await u.evaluate("__ask===null&&S.props.find(p=>p.id==5552).ok==1"))
            await u.evaluate("S.props.find(p=>p.id==5551).paid=1;window.__askR=true;window.__ask=null");await u.evaluate("approve(5551)");await W(300)
            ck('المدفوع ينشر مباشرة', await u.evaluate("__ask===null&&S.props.find(p=>p.id==5551).ok==1"))
            # publish path
            await u.evaluate("""(()=>{S.me={phone:'07799999999',role:'user',name:'مالك'};S.props=[];S.pays=[];S.cfg.price=5000;S.cfg.freePub=0;window.upListing=async()=>{};window.__askR=true;SPR.ready={ready:true,test:true};SPR.init=b=>({url:location.pathname+'#pay2',ref:'SPX9',amount:5000});tab='add';detail=null;draw()})()""");await W(500)
            await u.evaluate("$('ti').value='بيت للإيجار';$('pr').value='300000';$('pn').value='07711111111';$('pt').value='o'")
            await u.evaluate("window.__al='';try{if(window.SEL)0}catch(_){}");await u.evaluate("pub0()");await W(1200)
            st=await u.evaluate("JSON.stringify({n:S.props.length,pay:(S.props[0]||{}).pay,pays:S.pays.length,h:location.hash,al:__al})")
            ck('النشر المدفوع: الإعلان ينحفظ بانتظار الدفع بدون دفعة وهمية وينقل للبوابة', '"pay":"due"' in st and '"pays":0' in st and '#pay2' in st, st)
            await u.evaluate("""(()=>{S.props=[];S.pays=[];SPR.ready={ready:false};location.hash='';tab='add';detail=null;draw()})()""");await W(500)
            await u.evaluate("$('ti').value='بيت للإيجار';$('pr').value='300000';$('pn').value='07711111111';$('pt').value='o'")
            await u.evaluate("pub0()");await W(1200)
            st=await u.evaluate("JSON.stringify({n:S.props.length,pay:(S.props[0]||{}).pay||'',pays:S.pays.length})")
            ck('البوابة غير مفعّلة: يرجع للطريقة القديمة', '"n":1' in st and '"pay":""' in st and '"pays":1' in st, st)
            await u.evaluate("S.me={phone:'07799999999',role:'user',name:'مالك'};S.props=[{id:5551,t:'house',st:'a',title:'x',owner:'07799999999',ok:0,pd:1,rj:0,paid:1}];S.nt=[{k:'pd',to:'07799999999',from:'support',pid:'5551',ts:Date.now(),u:1}];location.hash='';tab='notif';detail=null;draw()");await W(500)
            ck('نص إشعار الدفع', 'تم استلام دفعة إعلانك' in await u.evaluate("document.body.innerText"), (await u.evaluate("document.body.innerText"))[:300])
            # ---- pin via gateway
            await u.evaluate("""(()=>{S.me={phone:'07799999999',role:'user',name:'مالك'};S.cfg.pinPrice=25000;S.props=[{id:7771,t:'house',st:'a',title:'ثبتني',gov:'كركوك',city:'عرفة',price:1,owner:'07799999999',ok:1,pd:0,rj:0,ts:Date.now()}];window.SPC=[];SPR.ready={ready:true};SPR.init={url:location.pathname+'#pin',ref:'SPP',amount:25000};window.__askR=true;window.__ask=null;tab='mine';detail=null;draw()})()""");await W(400)
            await u.evaluate("pinReq(7771)");await W(700)
            ck('التثبيت: يفتح الدفع بنوع pin', await u.evaluate("SPC.some(c=>c[0]=='init'&&c[1].kind=='pin'&&c[1].pid=='7771')&&location.hash=='#pin'&&(__ask||'').includes(iqd(25000))"), await u.evaluate("JSON.stringify([SPC,__ask,location.hash])"))
            await u.evaluate("SPR.ready={ready:false};window.SPC=[];S.chats={};location.hash=''");await u.evaluate("pinReq(7771)");await W(500)
            ck('التثبيت بدون بوابة: الطريقة القديمة', await u.evaluate("!!S.props[0].pq&&!SPC.some(c=>c[0]=='init')"))
            # ---- housing request fee
            await u.evaluate("""(()=>{S.wt=[];S.cfg.wantPrice=1000;window.SPC=[];SPR.ready={ready:true};SPR.init={url:location.pathname+'#want',ref:'SPW',amount:1000};window.__ask=null;WE=null;tab='wform';detail=null;try{wOpen()}catch(e){}})()""");await W(600)
            await u.evaluate("wSave()");await W(900)
            st=await u.evaluate("JSON.stringify({w:S.wt.map(w=>({pay:w.pay,id:w.id})),c:SPC.filter(c=>c[0]=='init').map(c=>c[1].kind),h:location.hash,a:__ask})")
            ck('طلب السكن: رسوم 1000 + دفع بنوع want', '"pay":"due"' in st and '"want"' in st and '#want' in st and '١٬٠٠٠' in st, st)
            await u.evaluate("location.hash='';tab='wmine';detail=null;draw()");await W(400)
            t=await u.evaluate("document.body.innerText")
            ck('طلباتي: بانتظار الدفع + زر الدفع', 'بانتظار الدفع' in t and 'لإكمال النشر' in t, t[:300])
            await u.evaluate("S.me={phone:'07700000009',role:'admin',name:'مدير'};window.__askR=false;window.__ask=null");await u.evaluate("wOk(S.wt[0].id)");await W(300)
            ck('الإدارة: تحذير قبل نشر طلب غير مدفوع', await u.evaluate("(__ask||'').includes('ما مدفوع')&&!+S.wt[0].ok"))
            await u.evaluate("S.me={phone:'07799999999',role:'user',name:'مالك'};window.__askR=true;localStorage.setItem('ejari_sp',JSON.stringify({ref:'SPW',pid:S.wt[0].id,kind:'want',ts:Date.now()}));SPR.status={paid:true,kind:'want'};window.__al=''");await u.evaluate("spCheck(0)");await W(400)
            ck('رجوع بعد دفع الطلب: رسالة + طلباتي', await u.evaluate("__al.includes('طلبك صار بالمراجعة')&&tab=='wmine'"))
            await u.evaluate("S.nt=[{k:'wpd',to:'07799999999',from:'support',pid:S.wt[0].id,ts:Date.now(),u:1}];tab='notif';draw()");await W(400)
            ck('إشعار دفعة طلب السكن', 'تم استلام دفعة طلب السكن' in await u.evaluate("document.body.innerText"))
        except Exception:
            traceback.print_exc();ck('exception',0)
        ck('لا أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
asyncio.run(main())
