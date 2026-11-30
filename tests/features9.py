"""New home screen (homeX) and the classic toggle"""
import os, subprocess, sys, time, traceback, asyncio, shutil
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
        br=await p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        ctx=await br.new_context(viewport={'width':390,'height':844},service_workers='block',accept_downloads=True)
        async def rsb(r):
            u=r.request.url
            if 'pdf-lib' in u: await r.fulfill(status=200,content_type='application/javascript',body=PDFLIB)
            elif 'supabase' in u: await r.fulfill(status=200,content_type='application/javascript',body=MOCK)
            else: await r.abort()
        await ctx.route('**/cdn.jsdelivr.net/**',rsb);await ctx.route('**/fonts.g*/**',lambda r:r.abort());await ctx.route('**/unpkg.com/**',lambda r:r.abort())
        ctx.set_default_timeout(8000)
        u=await ctx.new_page();u.on('pageerror',lambda e:ERR.append(str(e)))
        await u.goto(B);await u.wait_for_timeout(900)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await u.reload();await u.wait_for_timeout(1000)
        W=lambda ms=500:u.wait_for_timeout(ms)
        try:
            await u.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};window.pullAll=async()=>{};S.me={phone:'07799999999',role:'user',name:'أحمد علي'};S.wt=[];const mk=(id,t,x)=>Object.assign({id,t,st:'a',title:'عقار '+id,gov:'كركوك',city:'عرفة',price:300000,phone:'07700000001',owner:'07700000001',ok:1,pd:0,rj:0,ts:Date.now(),rn:Date.now(),pp:'rent'},x||{});
              S.props=[mk(1,'house'),mk(2,'apt'),mk(3,'apt',{pin:1,pe:Date.now()+864e5,title:'شقة مميزة'}),mk(4,'shop'),mk(5,'house',{pp:'sale',title:'بيت للبيع'})];F.g='كركوك';F.c='';F.t='';F.q='';F.max='';S.hv=0;tab='home';detail=null;draw()})()""");await W(600)
            t=await u.evaluate("document.querySelector('#app').innerText")
            ck('الواجهة الجديدة افتراضية: ترحيب باسم المستخدم + الموقع + البحث', await u.evaluate("!!document.querySelector('.hx .hxh input')") and 'هلا أحمد' in t and 'كركوك' in t, t[:200])
            ck('مربعات بيوت وشقق بالعدد الصحيح', await u.evaluate("(()=>{const b=[...document.querySelectorAll('.hxg button')].map(x=>x.textContent);return b[0].includes('بيوت')&&b[0].includes('1 ')&&b[1].includes('شقق')&&b[1].includes('2 ')})()"), await u.evaluate("[...document.querySelectorAll('.hxg button')].map(x=>x.innerText).join('|')"))
            ck('للإيجار افتراضي + 6 أنواع ثانية + خدمتين', await u.evaluate("F.pp==='rent'&&document.querySelectorAll('.hxm button.on').length==1&&document.querySelectorAll('.hxc button').length==6&&document.querySelectorAll('.hxv button').length==2&&document.querySelector('.hxc').innerText.includes('مشتملات')&&document.querySelector('.hxc').innerText.includes('مخازن')&&document.querySelector('.hxc').innerText.includes('مزارع')"))
            ck('شريط المميز يعرض الإعلان المثبت', await u.evaluate("document.querySelectorAll('.hxf button').length==1&&document.querySelector('.hxf').innerText.includes('شقة مميزة')"))
            await u.evaluate("document.querySelectorAll('.hxg button')[1].click()");await W(400)
            ck('كبسة شقق تفلتر القائمة وتعلّم المربع', await u.evaluate("F.t==='apt'&&document.querySelectorAll('#list .card').length==2&&document.querySelectorAll('.hxg button')[1].classList.contains('sel')&&$('lh').textContent.includes('شقق')"), await u.evaluate("[F.t,document.querySelectorAll('#list .card').length,$('lh')&&$('lh').textContent].join('|')"))
            ck('المميز ينخفي وقت الفلترة + زر مسح الفلتر', await u.evaluate("!document.querySelector('.hxf')&&document.querySelector('.hxt button')&&document.querySelector('.hxt button').innerText.includes('مسح')"))
            await u.evaluate("document.querySelectorAll('.hxg button')[1].click()");await W(400)
            ck('كبسة ثانية تلغي الفلتر (يبقى الإيجار بس)', await u.evaluate("F.t===''&&document.querySelectorAll('#list .card').length==4"))
            await u.evaluate("document.querySelectorAll('.hxm button')[1].click()");await W(400)
            ck('تبويب للبيع يعرض البيع بس وأنواعه (أراضي)', await u.evaluate("F.pp==='sale'&&document.querySelectorAll('#list .card').length==1&&document.querySelector('.hxc').innerText.includes('أراضي')&&$('lh').textContent.includes('للبيع')"))
            await u.evaluate("document.querySelectorAll('.hxm button')[0].click()");await W(400)
            await u.fill('.hxh input','شقة مميزة');await W(400)
            ck('البحث يفلتر وانت تكتب', await u.evaluate("document.querySelectorAll('#list .card').length==1"))
            await u.evaluate("F.q='';draw()");await W(300)
            b1=await u.evaluate("document.querySelector('.hxb .t').innerText")
            await u.evaluate("document.querySelectorAll('.hxd button')[1].click()");await W(300)
            b2=await u.evaluate("document.querySelector('.hxb .t').innerText")
            ck('نقاط البانر تبدّل الشريحة', b1!=b2 and 'ثبّت' in b2, b1+' | '+b2)
            await u.evaluate("document.querySelector('.hxf button').click()");await W(500)
            ck('كبسة الإعلان المميز تفتح صفحته', await u.evaluate("detail==3"))
            await u.evaluate("detail=null;S.wt=[{id:'1795000000001',u:'07711111111',g:'كركوك',t:'house',ok:1,pd:0,rj:0,ts:Date.now()}];draw()");await W(400)
            ck('عداد أحمر على طلبات السكن', await u.evaluate("(document.querySelectorAll('.hxv button')[0].querySelector('em')||{}).textContent==='1'"))
            await u.evaluate("document.querySelectorAll('.hxv button')[0].click()");await W(400)
            ck('مربع طلبات السكن يفتح صفحتها', await u.evaluate("tab==='wants'"))
            await u.evaluate("tab='set';draw()");await W(400)
            await u.evaluate("[...document.querySelectorAll('.mr')].find(x=>x.innerText.includes('الواجهة الكلاسيكية')).click()");await W(300)
            await u.evaluate("tab='home';draw()");await W(400)
            ck('مفتاح الواجهة الكلاسيكية يرجّع التصميم القديم', await u.evaluate("S.hv===1&&!document.querySelector('.hx')&&!!document.querySelector('#chips')"))
            ck('الاختيار ينحفظ', await u.evaluate("JSON.parse(localStorage.getItem('ejari5_pref')).hv===1"))
            await u.evaluate("S.hv=0;save();draw()");await W(300)
            ck('رجوع للجديدة', await u.evaluate("!!document.querySelector('.hx')"))
            await u.evaluate("S.me={phone:'g_x',name:'ضيف',guest:1,role:'guest'};draw()");await W(300)
            ck('الضيف يشوف «هلا بيك»', 'هلا بيك' in await u.evaluate("document.querySelector('.hxh').innerText"))
        except Exception:
            traceback.print_exc();ck('exception',0)
        try:
            r=await u.evaluate("""(()=>{window.pull=async()=>0;const n=Date.now(),mk=i=>({id:900+i,t:'house',pp:'rent',gov:'كركوك',city:'عرفة',price:200000,ok:1,pd:0,st:'a',owner:'077'+i,phone:'0770000000'+i,title:'ريل '+i,vid:'data:video/mp4;base64,AAAA',ts:n});
              S.props=[mk(1),mk(2),mk(3)];S.users=[];localStorage.ejari_rvh=1;tab='reels';detail=null;draw();
              const rl=document.querySelector('.rl'),all=document.querySelectorAll('.rv').length,inside=rl?rl.querySelectorAll(':scope > .rv').length:0;
              return [all,inside,rl.scrollHeight>rl.clientHeight]})()""")
            ck('الريلز: كل الريلات داخل الحاوية القابلة للتمرير (حتى تنتقل بينها)', r==[3,3,True], r)
        except Exception: traceback.print_exc(); ck('reels exception', False)
        ck('لا أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
asyncio.run(main())
