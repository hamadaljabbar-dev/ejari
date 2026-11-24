import os
"""v3.9.11: read receipts, locate-me, movers, otp section removed."""
import asyncio, subprocess, sys, time, traceback
from playwright.async_api import async_playwright
DIST = sys.argv[1]; PORT = sys.argv[2]; B = f'http://127.0.0.1:{PORT}/'
MOCK = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','tools','mock_supabase.js'), encoding='utf-8').read() + '\n' + open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'mock_ext.js'), encoding='utf-8').read()
PNG = '/tmp/house.png'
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
        await ctx.route('**/cdn.jsdelivr.net/**', rsb); await ctx.route('**/fonts.g*/**', lambda r: r.abort()); await ctx.route('**/unpkg.com/**', lambda r: r.abort())
        await ctx.add_init_script("""window.__toasts=[];new MutationObserver(ms=>{for(const m of ms)for(const n of m.addedNodes)if(n.classList&&n.classList.contains('tst'))window.__toasts.push(n.textContent)}).observe(document,{childList:true,subtree:true})""")
        ctx.set_default_timeout(8000)
        async def page(path):
            pg = await ctx.new_page(); pg.on('pageerror', lambda e: ERR.append(path + ': ' + str(e)))
            await pg.goto(B + path); await pg.wait_for_timeout(900); return pg
        W = lambda pg, ms=700: pg.wait_for_timeout(ms)
        db = lambda pg, expr: pg.evaluate(f"(()=>{{const D=JSON.parse(localStorage.MOCKDB);return {expr}}})()")
        T = lambda pg: pg.evaluate("window.__toasts.slice(-3)")
        async def yes(pg):
            for _ in range(3):
                await W(pg, 300)
                if await pg.query_selector('.dlg'): await pg.click('.dlg .dlb button:not(.s)')
        async def login(pg, ph, pw):
            await pg.evaluate("LGM='in';SU={};goLogin&&goLogin()"); await W(pg, 300)
            await pg.fill('#ph', ph); await pg.fill('#pw', pw); await pg.click('button:text-is("دخول")'); await W(pg, 1800)

        u = await page('')
        await u.evaluate(f"""(()=>{{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1');const D=JSON.parse(localStorage.MOCKDB);
          for(const [ph,pw,n] of [['{OWN}','9999','مكتب الفرات'],['{U}','1234','علي']]){{D.auth[ph]={{pw,id:'uid-'+ph}};D.tables.profiles.push({{id:'uid-'+ph,phone:ph,data:{{phone:ph,name:n,role:'user',uid:D.seq++,ban:0,credit:0,ts:Date.now()}}}})}}
          D.tables.props=D.tables.props||[];for(let i=0;i<3;i++){{const id=1700000000000+i;D.tables.props.push({{id:String(id),data:{{id,t:'apt',st:'a',title:'شقة الفرات '+(i+1),gov:'كركوك',city:'عرفة',price:300000,size:150,phone:'{OWN}',owner:'{OWN}',desc:'-',lat:35.47,lng:44.39,photos:[],photo:'',ok:1,pd:0,rj:0,ts:Date.now()-i}}}})}}
          localStorage.MOCKDB=JSON.stringify(D)}})()""")
        await u.reload(); await W(u, 1200)
        try:
            P='1700000000000'
            await login(u, U, '1234')
            await u.evaluate(f"dmk='{P}|{U}';tab='dm';draw()"); await W(u, 400)
            await u.fill('#mi', 'السلام عليكم'); await u.evaluate("sendDm()"); await W(u, 1500)
            ck('رسالة المرسل تظهر ✓ وحدة قبل ما تنشاف', await u.evaluate("document.querySelectorAll('.tk').length")==1 and await u.evaluate("document.querySelectorAll('.tk.sn').length")==0)
            await u.evaluate("go('out')"); await W(u, 800)
            await login(u, OWN, '9999'); await u.evaluate(f"dmk='{P}|{U}';tab='dm';draw()"); await W(u, 2000)
            rd = await db(u, "(D.tables.reads||[]).map(r=>r.data)")
            ck('فتح الطرف الثاني للمحادثة يسجل «شاف»', len(rd)==1 and rd[0]['by']==OWN and rd[0]['k']==f'{P}|{U}', rd)
            await u.evaluate("go('out')"); await W(u, 800)
            await login(u, U, '1234'); await u.evaluate(f"dmk='{P}|{U}';tab='dm';draw()"); await W(u, 1000)
            ck('المرسل يشوف ✓✓ بعد ما الطرف الثاني شاف', await u.evaluate("document.querySelectorAll('.tk.sn').length")==1)
            # support chat
            await u.evaluate("tab='chat';draw()"); await W(u, 300)
            await u.fill('#mi', 'أحتاج مساعدة'); await u.evaluate("sendMsg()"); await W(u, 1200)
            ck('شات الدعم: ✓ وحدة قبل ما الدعم يشوف', await u.evaluate("document.querySelectorAll('.tk').length")==1 and await u.evaluate("document.querySelectorAll('.tk.sn').length")==0)
            await u.evaluate("""(()=>{const D=JSON.parse(localStorage.MOCKDB);D.tables.reads.push({id:'%s|07705020400',data:{k:'%s',by:'07705020400',to:'%s',ts:Date.now()+5}});localStorage.MOCKDB=JSON.stringify(D)})()""" % (U,U,U))
            await u.evaluate("pull('reads')"); await W(u, 800); await u.evaluate("draw()"); await W(u, 300)
            ck('شات الدعم: ✓✓ بعد ما الدعم شاف', await u.evaluate("document.querySelectorAll('.tk.sn').length")==1)
            # locate-me + publish
            await u.evaluate("tab='add';draw()"); await W(u, 800)
            ck('زر «حدّد موقعي» موجود بالنشر', await u.query_selector('#lmb'))
            await u.evaluate("navigator.geolocation.getCurrentPosition=(ok)=>ok({coords:{latitude:35.4701,longitude:44.3902}});locMe()"); await W(u, 600)
            la = await u.evaluate("$('la').value+'|'+$('lo').value")
            ck('الزر يعبي الإحداثيات', la=='35.47010|44.39020', la)
            await u.evaluate("go('out')"); await W(u, 800)
            # movers
            await login(u, '07705020400', '1234') if False else None
            await u.evaluate("S.movers=[{id:1,name:'نقل الفرات',phones:['07701111111','07802222222'],phone:'07701111111',area:'كركوك',desc:'نقل أثاث',img:''}];tab='move';draw()"); await W(u, 400)
            ck('صفحة النقل تعرض كل الأرقام', await u.evaluate("document.querySelectorAll('a[href^=\"tel:\"]').length")>=2)
            ck('ما بقى قسم رموز التحقق', 'otpAdm' not in await u.evaluate("document.documentElement.outerHTML") and await u.evaluate("typeof otpAdm")=='undefined')
        except Exception: traceback.print_exc(); ck('features2 exception', False)
        ck('ماكو أخطاء JavaScript', not ERR, ERR)
        await br.close()
    srv.terminate(); print(f'TOTAL {len(R)} PASS {sum(R)}')
asyncio.run(main())
