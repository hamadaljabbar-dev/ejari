"""Technicians app (phase 1): registration in /tech/, review states, availability switch, admin review list."""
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
        # ---- technicians app
        t=await page('tech/')
        try:
            lt=await t.evaluate("document.body.innerText")
            ck('تطبيق الفنيين: شاشة الدخول باسم الفنيين وبدون «دخول كضيف»', 'إيجاري للفنيين' in lt and 'الدخول كضيف' not in lt and 'دخول' in lt, lt[:200])
            ck('تطبيق الفنيين يعرف نفسه (APP=tech) وما يعرض شاشة التشويق', await t.evaluate("APP==='tech'&&TECH===true&&!ADMINAPP&&!tzLive()"))
            await t.evaluate("window.pull=async()=>0;window.pullSoon=()=>{};S.me={phone:'07712345678',name:'فني',role:'user'};S.tc=[];LG=false;draw()");await t.wait_for_timeout(500)
            ck('فني جديد: نموذج التسجيل بدون شريط سفلي وفيه 14 تخصصاً', await t.evaluate("document.querySelector('h1').innerText.includes('سجّل كفني')&&document.querySelectorAll('.tcks button').length===14&&$('nav').innerHTML===''"))
            await t.evaluate("window.__im=0;window.initMaps=()=>{window.__im++};S.tc=[];TCS=2;draw()");await t.wait_for_timeout(300)
            ck('نموذج الفني: الخريطة تتهيّأ (initMaps) بعد الرسم', await t.evaluate("window.__im>=1&&!!document.querySelector('.lmap')"))
            await t.evaluate("TCS=1;draw();document.getElementById('tc_n').value='علي حسين محمد';tcTog('el');tcTog('pt')");await t.wait_for_timeout(300)
            ck('اختيار التخصصات ينحفظ مع الاسم', await t.evaluate("document.getElementById('tc_n').value==='علي حسين محمد'&&tcDraft().ks.join()==='el,pt'&&document.querySelectorAll('.tcks button:not(.s)').length===2"))
            await t.evaluate("window.toast=()=>{};tcSend()");await t.wait_for_timeout(200)
            ck('إرسال ناقص (بدون موقع وهوية) ما ينقبل', await t.evaluate("!(S.tc||[]).length"))
            await t.evaluate("TCS=2;draw();document.getElementById('la').value='35.46';document.getElementById('lo').value='44.39';tcDraft().doc='11111111-1111-1111-1111-111111111111/a.jpg';tcDraft().pic='11111111-1111-1111-1111-111111111111/p.jpg';tcSend()");await t.wait_for_timeout(400)
            r=await t.evaluate("({tc:S.tc[0],txt:document.body.innerText})")
            ck('بعد الإرسال: الحالة قيد المراجعة والبيانات صحيحة', r['tc'] and r['tc']['pd']==1 and r['tc']['ok']==0 and r['tc']['id']=='07712345678' and r['tc']['ks']==['el','pt'] and r['tc']['rad']==10 and 'قيد المراجعة' in r['txt'], r)
            await t.evaluate("S.tc[0].ok=1;S.tc[0].pd=0;draw()");await t.wait_for_timeout(300)
            ck('بعد الموافقة: حساب مفعّل وزر «متاح»', await t.evaluate("document.body.innerText.includes('حسابك مفعّل')&&!!document.querySelector('.mr .sw')"))
            await t.evaluate("tcAvail()");await t.wait_for_timeout(200)
            ck('زر «متاح» يشتغل', await t.evaluate("S.tc[0].on===1&&document.querySelector('.mr .sw').classList.contains('on')"))
            await t.evaluate("S.tc[0].ok=0;S.tc[0].rj=1;S.tc[0].rr='صورة الهوية غير واضحة';S.tc[0].on=0;draw()");await t.wait_for_timeout(300)
            ck('عند الرفض يظهر السبب وزر التعديل', await t.evaluate("document.body.innerText.includes('صورة الهوية غير واضحة')&&document.body.innerText.includes('تعديل بياناتي')"))
            await t.evaluate("tcEdit()");await t.wait_for_timeout(300)
            ck('التعديل يفتح النموذج بالبيانات الحالية', await t.evaluate("document.getElementById('tc_n').value==='علي حسين محمد'&&document.querySelectorAll('.tcks button:not(.s)').length===2"))
        except Exception:
            ck('سيناريو الفني', False, traceback.format_exc()[-500:])
        # ---- admin review
        a=await page('admin/')
        try:
            await a.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};S.me={phone:'07705020400',name:'المدير',role:'admin'};S.users=[S.me];S.sv=[];
              S.tc=[{id:'07711111111',u:'07711111111',n:'كهربائي أول',ks:['el'],la:35.4,lo:44.3,rad:10,doc:'x/y.jpg',ok:0,pd:1,rj:0,on:0,ts:2},{id:'07722222222',u:'07722222222',n:'صباغ ثاني',ks:['pt','wt'],la:35.5,lo:44.4,rad:20,doc:'',ok:1,pd:0,rj:0,on:1,ts:1}];tab='svq';SVV='t';draw()})()""");await a.wait_for_timeout(500)
            tx=await a.evaluate("document.body.innerText")
            ck('الإدارة: قائمة الفنيين مع الحالة', 'كهربائي أول' in tx and 'صباغ ثاني' in tx and 'بانتظار المراجعة' in tx and 'مقبول' in tx, tx[:300])
            ck('الإدارة: عدّاد الفنيين المنتظرين على تبويب الخدمات', await a.evaluate("[...document.querySelectorAll('#nav .bdg')].some(b=>b.innerText.trim()==='1')"))
            await a.evaluate("tcSet('07711111111','ok')");await a.wait_for_timeout(300)
            ck('قبول فني', await a.evaluate("S.tc[0].ok===1&&S.tc[0].pd===0"))
            await a.evaluate("window.prompt=()=>'صورة غير واضحة';tcSet('07711111111','rj')");await a.wait_for_timeout(300)
            ck('رفض فني بسبب', await a.evaluate("S.tc[0].rj===1&&S.tc[0].ok===0&&S.tc[0].rr==='صورة غير واضحة'&&S.tc[0].on===0"))
            await a.evaluate("SVV='r';draw()");await a.wait_for_timeout(300)
            ck('الإدارة: تبويب الطلبات يرجع لصفحة الطلبات', await a.evaluate("document.body.innerText.includes('لا طلبات')||document.body.innerText.includes('طلبات الصيانة')"))
        except Exception:
            ck('سيناريو الإدارة', False, traceback.format_exc()[-500:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
