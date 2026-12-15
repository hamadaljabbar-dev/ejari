"""Launch teaser «نزلني»: mystery screen, name masking, guessing game, early access, admin controls"""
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
        await ctx.route('**/vendor/supabase.js',rsb);await ctx.route('**/cdn.jsdelivr.net/**',rsb);await ctx.route('**/fonts.g*/**',lambda r:r.abort());await ctx.route('**/unpkg.com/**',lambda r:r.abort())
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        u=await ctx.new_page();u.on('pageerror',lambda e:ERR.append(str(e)))
        await u.goto(B);await u.wait_for_timeout(900)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await u.reload();await u.wait_for_timeout(1000)
        W=lambda ms=500:u.wait_for_timeout(ms)
        try:
            await u.evaluate("""(()=>{window.pull=async()=>0;try{netScr(0)}catch(_){}window.pullSoon=()=>{};window.__rpc=[];window.__ans={};sb.rpc=async(n,a)=>{__rpc.push([n,a]);return {data:typeof __ans[n]==='function'?__ans[n](a):__ans[n]}};
              S.cfg.teaser={on:1,title:'نزلني',start:new Date(Date.now()-3*864e5).toISOString(),end:new Date(Date.now()+5*864e5).toISOString(),hints:'تطبيق عراقي جديد\\nيخص السكن\\nأول حرف: إ\\nآخر حرف: ي',win:50,prize:'كارت 5,000'};
              __ans.teaser_stats={users:120,solved:7};S.me={phone:'g_zz',name:'ضيف',guest:1,role:'guest'};S.users=[];tab='home';detail=null;draw()})()""");await W(700)
            t=await u.evaluate("document.querySelector('#app').innerText")
            ck('شاشة نزلني تطلع للضيف بالعنوان والعداد', 'نزلني' in t and await u.evaluate("!!document.querySelector('#tzc .tzk')"), t[:200])
            ck('تلميحين بس بعد 3 أيام (تلميح كل يومين)', await u.evaluate("document.querySelectorAll('.tzhn').length==2"))
            ck('ماكو اسم إيجاري لا بالشاشة ولا بعنوان الصفحة', 'إيجاري' not in t and await u.evaluate("document.title==='نزلني'"))
            ck('الشريط العلوي والسفلي مخفيين', await u.evaluate("$('nav').innerHTML===''&&$('tb').innerHTML===''"))
            ck('عداد المسجلين والمخمّنين', '120 مسجّل' in await u.evaluate("document.querySelector('#tzst').innerText"))
            await W(3300)
            ft=await u.evaluate("[...document.querySelectorAll('#app .ft')].map(x=>x.innerText)")
            ck('الحقوق تظهر مرة وحدة (ما تتكرر مع عدّاد الثواني) وبدون اسم التطبيق', len(ft)==1 and 'إيجاري' not in ft[0], ft[:3])
            await u.evaluate("[...document.querySelectorAll('.tz button')].find(b=>b.innerText.includes('سجّل')).click()");await W(600)
            lt=await u.evaluate("document.body.innerText")
            ck('شاشة التسجيل بدون اسم التطبيق', 'إيجاري' not in lt and ('تسجيل' in lt or 'حساب' in lt), lt[:200])
            ck('شاشة التسجيل بدون جملة «منصة العقارات» أثناء التشويق', 'العقارات' not in lt, lt[:300])
            await u.evaluate("LG=false;S.me={phone:'07799999999',name:'سارة',role:'user'};S.users=[S.me];draw()");await W(500)
            ck('المسجّل يشوف خانة التخمين', await u.evaluate("!!document.querySelector('#tzi')"))
            await u.evaluate("__ans.teaser_guess={ok:false,left:8};$('tzi').value='عقاري'");await u.evaluate("tzGuess()");await W(500)
            ck('تخمين غلط: رسالة وعدد المحاولات', 'باقيلك 8' in await u.evaluate("document.querySelector('.tz').innerText") and await u.evaluate("__rpc.some(r=>r[0]==='teaser_guess'&&r[1].g==='عقاري')"))
            await u.evaluate("__ans.teaser_guess={ok:true,rank:3,code:'NZ7K4QXM'};$('tzi').value='ايجاري'");await W(1300);await u.evaluate("tzGuess()");await W(700)
            ft=await u.evaluate("document.querySelector('.tz').innerText")
            ck('تخمين صح: يطلع كارت للخدش والخانة تختفي', 'صح' in ft and await u.evaluate("!!document.querySelector('#tzcv')&&!document.querySelector('#tzi')"), ft[:300])
            ck('نص الجائزة: 40 رابح بالقرعة ورصيد 50,000', '50 رابح' in ft or ('رابح بالقرعة' in ft and 'كارت 5,000' in ft), ft[:300])
            bx=await u.evaluate("(()=>{const r=$('tzcv').getBoundingClientRect();return [r.left,r.top,r.width,r.height]})()")
            for row in range(6):
                y=bx[1]+8+row*(bx[3]-16)/5
                await u.mouse.move(bx[0]+4,y);await u.mouse.down();await u.mouse.move(bx[0]+bx[2]-4,y,steps=12);await u.mouse.up()
            await W(1100)
            ck('بعد الخدش يطلع الكود وينحفظ', await u.evaluate("!document.querySelector('#tzcv')&&document.querySelector('.tzcd b').innerText==='NZ7K4QXM'&&lsj('ejari_tzsc','')==='NZ7K4QXM'"))
            await u.evaluate("draw()");await W(300)
            ck('الكود يبقى مكشوف بعد إعادة الرسم', await u.evaluate("!document.querySelector('#tzcv')&&!!document.querySelector('.tzsc.on')"))
            ck('الجواب ما ينكتب بالشاشة', 'إيجاري' not in ft)
            await u.evaluate("__ans.teaser_ea=false;document.querySelector('.tzea').open=true;$('tze').value='XX';window.__al='';window.alert=m=>{window.__al=m}");await u.evaluate("tzEa()");await W(400)
            ck('كود مكتب غلط ينرفض', await u.evaluate("__al.includes('غير صحيح')&&!!document.querySelector('.tz')"))
            await u.evaluate("__ans.teaser_ea=true;document.querySelector('.tzea').open=true;$('tze').value='OFFICE7'");await u.evaluate("tzEa()");await W(600)
            ck('كود المكتب الصحيح يدخل التطبيق قبل الافتتاح', await u.evaluate("!document.querySelector('.tz')&&!!document.querySelector('.hx')"))
            await u.evaluate("S.me={phone:'07700000009',name:'مدير',role:'admin'};draw()");await W(400)
            ck('الإدارة تشوف التطبيق عادي', await u.evaluate("!document.querySelector('.tz')"))
            await u.evaluate("window.ask=async()=>true;__ans.teaser_draw=40;__ans.teaser_winners={cards:120,drawn:true,list:[{phone:'07711112222',code:'NZAB23CD',red:true,name:'علي'}]};TZW=null");await u.evaluate("tzReveal()");await W(600)
            ck('الكشف يسوي القرعة بعدد الرابحين ويطفي الوضع', await u.evaluate("__rpc.some(r=>r[0]==='teaser_draw'&&r[1].n===50)&&+S.cfg.teaser.on===0&&!!S.cfg.teaser.revealedAt"))
            ck('قائمة الرابحين بالإدارة بالرقم والكود', await u.evaluate("(()=>{const h=tzAdm();return h.includes('tzwl')})()") and 'NZAB23CD' in await u.evaluate("tzWL()"))
            await u.evaluate("S.cfg.teaser.on=1;delete S.cfg.teaser.revealedAt")
            ck('الأجوبة والكود ما ينحفظون بالإعدادات العامة', await u.evaluate("(()=>{S.cfg.tzAns='إيجاري';S.cfg.tzCode='OFFICE7';const st=JSON.stringify(RO.settings()),se=JSON.stringify(RO.secret());return !st.includes('OFFICE7')&&!st.includes('tzAns')&&se.includes('OFFICE7')&&se.includes('tzAns')})()"))
            await u.evaluate("S.me={phone:'07799999999',name:'سارة',role:'user'};S.cfg.teaser.on=0;draw()");await W(400)
            ck('من ينطفي وضع الإطلاق يرجع التطبيق والاسم', await u.evaluate("!document.querySelector('.tz')&&document.title.includes('إيجاري')"))
            await u.evaluate("S.cfg.teaser.revealedAt=Date.now();__ans.teaser_redeem=a=>({st:a.code.toUpperCase()==='NZ7K4QXM'?'won':'bad'});tzRed()");await W(500)
            await u.evaluate("$('tzrc').value='nzxxxxxx'");await u.evaluate("tzRedGo()");await W(400)
            ck('بعد الكشف: كود غلط ينرفض', 'غير صحيح' in await u.evaluate("$('tzrr').innerText"))
            await W(1300);await u.evaluate("$('tzrc').value='nz7k4qxm'");await u.evaluate("tzRedGo()");await W(400)
            ck('بعد الكشف: الكود الرابح يطلع «ربحت»', 'ربحت' in await u.evaluate("$('tzrr').innerText") and await u.evaluate("TZK.red===true&&TZK.win===true"))
            await u.evaluate("closeSheet(1);tab='set';draw()");await W(400)
            ck('صف «كود نزلني» بالإعدادات بعد الكشف', 'نزلني' in await u.evaluate("document.querySelector('#app').innerText"))
            await u.evaluate("__ans.teaser_redeem={st:'lost'};TZE=0;tzRed()");await W(400);await u.evaluate("$('tzrc').value='NZ7K4QXM';tzRedGo()");await W(400)
            ck('الكود الخسران يطلع «ما حالفك الحظ»', 'ما حالفك الحظ' in await u.evaluate("$('tzrr').innerText"))
            await u.evaluate("closeSheet(1)")
        except Exception:
            traceback.print_exc();ck('exception',0)
        ck('لا أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
asyncio.run(main())
