import os
"""v3.9.58: trending (paid) section + admin-only Kirkuk projects"""
import subprocess, sys, time, traceback
from playwright.async_api import async_playwright
import asyncio
DIST = sys.argv[1]; PORT = sys.argv[2]; B = f'http://127.0.0.1:{PORT}/'
MOCK = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','tools','mock_supabase.js'), encoding='utf-8').read() + '\n' + open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'mock_ext.js'), encoding='utf-8').read()
R = []; ERR = []
def ck(name, ok, d=''):
    R.append(bool(ok)); print(('PASS ' if ok else 'FAIL ') + name + (f' -- {d}' if d and not ok else ''), flush=True)
OWN = '07799999999'; U = '07711111111'
async def main():
    srv = subprocess.Popen(['python3', '-m', 'http.server', PORT, '--bind', '127.0.0.1'], cwd=DIST, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(1)
    async with async_playwright() as p:
        br = await p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
        ctx = await br.new_context(viewport={'width': 390, 'height': 844}, service_workers='block')
        async def rsb(r):
            if 'supabase' in r.request.url: await r.fulfill(status=200, content_type='application/javascript', body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb); await ctx.route('**/fonts.g*/**', lambda r: r.abort()); await ctx.route('**/unpkg.com/**', lambda r: r.abort())
        ctx.set_default_timeout(8000)
        async def page(path):
            pg = await ctx.new_page(); pg.on('pageerror', lambda e: ERR.append(path + ': ' + str(e)))
            await pg.goto(B + path); await pg.wait_for_timeout(900); return pg
        W = lambda pg, ms=700: pg.wait_for_timeout(ms)
        db = lambda pg, expr: pg.evaluate(f"(()=>{{const D=JSON.parse(localStorage.MOCKDB);return {expr}}})()")
        async def login(pg, ph, pw):
            await pg.evaluate("LGM='in';SU={};goLogin&&goLogin()"); await W(pg, 300)
            await pg.fill('#ph', ph); await pg.fill('#pw', pw); await pg.click('button:text-is("دخول")'); await W(pg, 1800)
        u = await page('')
        await u.evaluate("""(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()"""); await u.reload(); await W(u, 1000)
        try:
            now = await u.evaluate("Date.now()")
            await u.evaluate("""(()=>{const mk=(id,t,x)=>Object.assign({id,t:'house',st:'a',title:t,gov:'كركوك',city:'عرفة',price:400000,size:200,phone:'07700000001',owner:'07700000001',ok:1,pd:0,rj:0,ts:Date.now()},x||{});
              S.props=[mk(1,'عادي'),mk(2,'رائج فعال',{tr:1,tre:Date.now()+864e5}),mk(3,'رائج منتهي',{tr:1,tre:Date.now()-1000}),mk(4,'رائج بانتظار مراجعة',{tr:1,ok:0,pd:1})];
              S.me=S.me||{guest:1};tab='home';detail=null;draw()})()""")
            await W(u, 600)
            hs = await u.evaluate("[...document.querySelectorAll('.hs')].map(x=>x.innerText).join('|')")
            ck('قسم الأكثر رواجاً يظهر الفعال فقط', 'الأكثر رواجاً' in await u.evaluate("document.body.innerText") and 'رائج فعال' in hs and 'رائج منتهي' not in hs and 'بانتظار' not in hs and 'عادي' not in hs, hs)
            await u.evaluate("S.props=S.props.filter(p=>p.id!=2);draw()"); await W(u, 300)
            ck('ما يظهر القسم بدون إعلانات رائجة', 'الأكثر رواجاً' not in await u.evaluate("document.body.innerText"))
            ck('trBtn يعرض السعر لإعلان منشور', '١٥٬٠٠٠' in await u.evaluate("trBtn(S.props[0])"))
            ck('trBtn فارغ لإعلان تحت المراجعة', await u.evaluate("trBtn(S.props[2])") == '')
            # projects: strip + sheet
            await u.evaluate("S.projects=[{id:'p1',n:'مجمع النخيل السكني',d:'شركة الأمل',a:'طريق بغداد',p:'يبدأ من 90 مليون',s:'c',t:'07701234567',x:'وصف المشروع',ph:[],on:1,ts:Date.now()},{id:'p2',n:'مشروع مخفي',a:'x',on:0,ts:1}];draw()"); await W(u, 500)
            hs = await u.evaluate("[...document.querySelectorAll('.hs')].map(x=>x.innerText).join('|')")
            ck('قسم المشاريع الجديدة يظهر المنشور فقط', 'مشاريع جديدة في كركوك' in await u.evaluate("document.body.innerText") and 'مجمع النخيل' in hs and 'مخفي' not in hs, hs)
            await u.evaluate("document.querySelectorAll('.hs.sc')[document.querySelectorAll('.hs.sc').length-1].querySelector('.bc').click()"); await W(u, 600)
            st = await u.evaluate("(document.getElementById('sht')||{innerText:''}).innerText")
            ck('نافذة تفاصيل المشروع', 'شركة الأمل' in st and 'طريق بغداد' in st and 'اتصال' in st and 'واتساب' in st, st)
            await u.evaluate("closeSheet(1)")
        except Exception:
            ck('سيناريو المستخدم', False, traceback.format_exc()[-400:])
        # ---- admin
        a = await page('admin/')
        try:
            await a.evaluate("""(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()"""); await a.reload(); await W(a, 1000)
            await a.fill('#ph', '07705020400'); await a.fill('#pw', '0770'); await a.click('button:has-text("دخول")'); await W(a, 2000)
            await a.evaluate("tab='aset';AGO['الأكثر رواجاً (مدفوع)']=1;AGO['مشاريع كركوك الجديدة']=1;draw()"); await W(a, 600)
            ck('مجموعات الإعدادات موجودة', await a.evaluate("!!document.querySelector('#tp1')&&document.body.innerText.includes('مشاريع كركوك الجديدة')"))
            await a.fill('#tp1', '20000'); await a.fill('#tp2', '5'); await a.evaluate("saveTr()"); await W(a, 1500)
            ck('حفظ سعر ومدة الرواج', await db(a, "D.tables.settings[0].data.cfg.trPrice") == 20000 and await db(a, "D.tables.settings[0].data.cfg.trDays") == 5)
            await a.evaluate("PJD={ph:[],s:'c'};draw()"); await W(a, 400)
            await a.fill('#pj_n', 'برج كركوك الجديد'); await a.fill('#pj_d', 'شركة النور'); await a.fill('#pj_a', 'الواسطي'); await a.fill('#pj_p', 'من 120 مليون'); await a.fill('#pj_t', '07705551234'); await a.fill('#pj_x', 'شقق سكنية')
            await a.evaluate("pjSave()"); await W(a, 1500)
            pr = await db(a, "(D.tables.settings[0].data.projects||[])")
            ck('المدير ينشر مشروع جديد', len(pr)==1 and pr[0]['n']=='برج كركوك الجديد' and pr[0]['on']==1, pr)
            await a.evaluate("pjOn(S.projects[0].id)"); await W(a, 1200)
            ck('إخفاء المشروع', await db(a, "D.tables.settings[0].data.projects[0].on") == 0)
            await a.evaluate("S.projects[0].on=1;save()"); await W(a, 1000)
            # trToggle
            await a.evaluate("""(()=>{S.props=[{id:9,t:'house',st:'a',title:'اعلان للرواج',gov:'كركوك',city:'عرفة',price:1,owner:'07700000001',phone:'07700000001',ok:1,pd:0,rj:0,trq:Date.now(),ts:Date.now()}];draw()})()""")
            await a.evaluate("trToggle(9)"); await W(a, 800)
            ck('المدير يفعّل الأكثر رواجاً (مع مدة)', await a.evaluate("isTr(S.props[0])&&!S.props[0].trq&&S.props[0].tre>Date.now()"))
            await a.evaluate("trToggle(9)"); await W(a, 400)
            ck('المدير يلغي الأكثر رواجاً', await a.evaluate("!isTr(S.props[0])"))
        except Exception:
            ck('سيناريو المدير', False, traceback.format_exc()[-400:])
        ck('لا أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
asyncio.run(main())
