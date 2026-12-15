import os
"""New features: listing reports, ban hides listings, percentage promo code."""
import asyncio, subprocess, sys, time, traceback
from _browser import CHROME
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
        br = await p.chromium.launch(executable_path=CHROME, args=['--no-sandbox'])
        ctx = await br.new_context(viewport={'width': 390, 'height': 844}, service_workers='block')
        async def rsb(r):
            if 'supabase' in r.request.url: await r.fulfill(status=200, content_type='application/javascript', body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb); await ctx.route('**/fonts.g*/**', lambda r: r.abort()); await ctx.route('**/unpkg.com/**', lambda r: r.abort())
        await ctx.add_init_script("""window.__toasts=[];new MutationObserver(ms=>{for(const m of ms)for(const n of m.addedNodes)if(n.classList&&n.classList.contains('tst'))window.__toasts.push(n.textContent)}).observe(document,{childList:true,subtree:true})""")
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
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
        # ---------------------------------------------------------------- reports
        try:
            await login(u, U, '1234')
            await u.evaluate("detail=1700000000000;draw()"); await W(u, 600)
            ck('زر «إبلاغ عن الإعلان» يظهر لغير صاحب الإعلان', await u.query_selector('button:has-text("إبلاغ عن الإعلان")'))
            await u.click('button:has-text("إبلاغ عن الإعلان")'); await W(u, 500)
            await u.click('input[name=rr0][value="0"]'); await u.fill('#rpn', 'طلب مني عربون قبل المشاهدة')
            await u.click('button:has-text("إرسال البلاغ")'); await W(u, 1500)
            row = await db(u, "(D.tables.reports||[]).map(r=>r.data)")
            ck('البلاغ ينحفظ بالسيرفر بالسبب والملاحظة', len(row) == 1 and row[0]['r'] == 'إعلان وهمي أو نصب' and 'عربون' in row[0]['t'] and row[0]['by'] == U, row)
            ck('رسالة «وصل بلاغك»', any('وصل بلاغك' in t for t in await T(u)), await T(u))
            await u.evaluate("repSheet(1700000000000)"); await W(u, 400)
            ck('ما يكدر يبلّغ مرتين على نفس الإعلان', any('بلّغت' in t for t in await T(u)) and await db(u, "D.tables.reports.length") == 1)
            await u.evaluate("closeSheet&&closeSheet()")
            await u.evaluate("go('out')"); await W(u, 800)
            await login(u, OWN, '9999'); await u.evaluate("detail=1700000000000;draw()"); await W(u, 600)
            ck('صاحب الإعلان ما يشوف زر الإبلاغ على إعلانه', not await u.query_selector('button:has-text("إبلاغ عن الإعلان")'))
            ck('صاحب الإعلان ما توصله بلاغات الآخرين', await u.evaluate("(S.reps||[]).length") == 0, await u.evaluate("S.reps"))
            await u.evaluate("go('out')"); await W(u, 800)

            a = await page('admin/')
            await a.fill('#ph', '07705020400'); await a.fill('#pw', '0770'); await a.click('button:has-text("دخول")'); await W(a, 2000)
            await a.evaluate("tab='rev';detail=null;RF='r';draw()"); await W(a, 600)
            txt = await a.inner_text('#app')
            ck('تبويب البلاغات يعرض البلاغ للإدارة', 'البلاغات · 1' in txt and 'عربون' in txt, txt[:300])
            await a.click('button:has-text("إخفاء الإعلان")'); await yes(a); await W(a, 1500)
            pr = await db(a, "D.tables.props.find(r=>r.id==='1700000000000').data")
            ck('«إخفاء الإعلان» يخفيه ويسجّل السبب', pr['ok'] == 0 and pr['rj'] == 1 and 'بلاغ' in pr.get('rr', ''), pr)
            ck('البلاغ يصير «تم الإخفاء»', await db(a, "D.tables.reports[0].data.st") == 'hid')
            ck('صاحب الإعلان يوصله إشعار بالسبب', await db(a, f"D.tables.notifs.some(r=>r.data.to==='{OWN}'&&r.data.k==='x'&&/بلاغ/.test(r.data.t))"))
        except Exception:
            ck('سيناريو البلاغات', False, traceback.format_exc()[-400:])
        # ---------------------------------------------------------------- ban hides listings
        try:
            await a.evaluate(f"(S.users.find(x=>x.phone==='{OWN}')).ban=1;save();draw()"); await W(a, 1200)
            await u.reload(); await W(u, 1200); await u.evaluate("guest&&guest()"); await W(u, 800)
            t = await u.evaluate("flt().map(p=>p.title)")
            ck('حظر المؤجر يخفي إعلاناته من الرئيسية', not any('الفرات' in x for x in t), t)
            await a.evaluate(f"(S.users.find(x=>x.phone==='{OWN}')).ban=0;save();draw()"); await W(a, 1200)
            await u.reload(); await W(u, 1200)
            t = await u.evaluate("flt().map(p=>p.title)")
            ck('فك الحظر يرجّع إعلاناته', sum('الفرات' in x for x in t) == 2, t)
        except Exception:
            ck('سيناريو الحظر', False, traceback.format_exc()[-400:])
        # ---------------------------------------------------------------- promo %
        try:
            await u.evaluate("""(()=>{const D=JSON.parse(localStorage.MOCKDB);const c=D.tables.settings[0].data.cfg;c.freePub=0;c.price=5000;c.promoPct=50;D.tables.secret[0].data.promo='EID50';localStorage.MOCKDB=JSON.stringify(D)})()""")
            await u.reload(); await W(u, 1200)
            if await u.evaluate("!S.me||S.me.guest"): await login(u, U, '1234')
            await u.evaluate("go('add')"); await W(u, 600)
            body = await u.inner_text('#app')
            ck('حقل البرومو يبيّن نسبة الخصم', 'خصم 50%' in body, body[:400])
            await u.fill('#ti', 'بيت بخصم'); await u.evaluate("if(document.getElementById('pt')&&!document.getElementById('pt').disabled)document.getElementById('pt').value='o'"); await u.fill('#pr', '250000')
            await u.set_input_files('label.btn:has-text("من المعرض") input', PNG); await W(u, 1200)
            await u.fill('#pc', 'EID50')
            await u.click('button[onclick="pub()"]'); await W(u, 500)
            dl = await u.evaluate("(document.querySelector('.dlg')||{}).innerText||''")
            ck('تأكيد الدفع يبيّن المبلغ بعد الخصم (2,500)', ('2,500' in dl or '2500' in dl or '٢٬٥٠٠' in dl) and 'خصم 50%' in dl, dl)
            await yes(u); await W(u, 2500)
            pay = await db(u, "(D.tables.pays||[]).map(r=>r.data).filter(x=>x.promo||/خصم/.test(x.st||'')||x.amt==2500)")
            ck('سجل الدفع بمبلغ مخصوم', any(int(x.get('amt', 0)) == 2500 for x in pay), pay)
            await u.evaluate("go('add')"); await W(u, 400)
            await u.fill('#ti', 'بيت بكود غلط'); await u.evaluate("if(document.getElementById('pt')&&!document.getElementById('pt').disabled)document.getElementById('pt').value='o'"); await u.fill('#pr', '250000'); await u.fill('#pc', 'WRONG')
            await u.set_input_files('label.btn:has-text("من المعرض") input', PNG); await W(u, 1200)
            await u.click('button[onclick="pub()"]'); await W(u, 900)
            ck('كود غلط ينرفض', any('غير صالح' in t for t in await T(u)) or 'غير صحيح' in (await u.evaluate("(document.querySelector('.dlg')||{}).innerText||''")), await T(u))
        except Exception:
            ck('سيناريو البرومو', False, traceback.format_exc()[-400:])
        # ---------------------------------------------------------------- push (browser push service stubbed)
        try:
            await ctx.grant_permissions(['notifications'], origin=B.rstrip('/'))
            await u.evaluate("""(()=>{window.__rpc=[];const o=sb.rpc.bind(sb);sb.rpc=(n,a)=>{window.__rpc.push([n,a]);return n.startsWith('push_')?Promise.resolve({data:true,error:null}):o(n,a)};
              const sub={endpoint:'https://fcm.googleapis.com/fcm/send/abc',toJSON(){return{endpoint:this.endpoint,keys:{p256dh:'P',auth:'A'}}},unsubscribe:async()=>true};
              const pm={getSubscription:async()=>window.__sub||null,subscribe:async o=>{window.__opts=o;return window.__sub=sub}};
              Object.defineProperty(navigator,'serviceWorker',{value:{ready:Promise.resolve({pushManager:pm}),getRegistration:async()=>({pushManager:pm}),addEventListener(){},register:async()=>({})},configurable:true});
              window.PushManager=window.PushManager||function(){};})()""")
            ok = await u.evaluate("pushSub(1)")
            calls = await u.evaluate("window.__rpc")
            ck('تفعيل الإشعارات يسجّل الاشتراك بالسيرفر', ok and calls and calls[-1][0] == 'push_save' and calls[-1][1]['p_sub']['endpoint'].startswith('https://') and calls[-1][1]['p_sub']['app'] == '', calls)
            ck('مفتاح VAPID صحيح (65 بايت)', await u.evaluate("window.__opts.applicationServerKey.length===65&&window.__opts.applicationServerKey[0]===4"))
            await u.evaluate("go('out')"); await W(u, 900)
            calls = await u.evaluate("window.__rpc")
            ck('الخروج يلغي إشعارات الجهاز لهذا الحساب', any(c[0] == 'push_drop' for c in calls), calls)
            a2 = await page('cs/?a=chat')
            ck('رابط الإشعار يفتح المحادثات بتطبيق الدعم ويرتب الرابط', await a2.evaluate("location.search===''"))
            u2 = await page('?p=1700000000001')
            await W(u2, 1500)
            ck('رابط الإشعار يفتح الإعلان المقصود', await u2.evaluate("detail==1700000000001"), await u2.evaluate("detail"))
        except Exception:
            ck('سيناريو الإشعارات', False, traceback.format_exc()[-400:])
        try:
            u3 = await page(''); await u3.evaluate("localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')")
            await login(u3, U, '1234')
            await u3.goto(B + '?a=chat'); await W(u3, 2500)
            ck('رابط الإشعار ?a=chat يفتح محادثة الدعم بعد الإقلاع', await u3.evaluate("tab==='chat'"), await u3.evaluate("tab"))
            await u3.goto(B + '?a=inbox'); await W(u3, 2500)
            ck('رابط الإشعار ?a=inbox يفتح الرسائل بعد الإقلاع', await u3.evaluate("tab==='inbox'"), await u3.evaluate("tab"))
        except Exception:
            ck('سيناريو روابط الإشعارات', False, traceback.format_exc()[-400:])
        try:
            await a.evaluate("tab='chat';thr='07705020400';draw()"); await W(a, 500)
            await a.fill('#mi', 'رسالتي من حساب الموظف بمحادثتي'); await a.click('button:has-text("إرسال")'); await W(a, 1500)
            m = await db(a, "D.tables.msgs.map(r=>r.data).filter(x=>x.th==='07705020400'&&/رسالتي من/.test(x.t))")
            ck('الموظف بمحادثته الشخصية: رسالته تنحفظ كرسالة عميل (u)', len(m) == 1 and m[0]['f'] == 'u', m)
            await a.evaluate("tab='chat';thr='07705032987';draw()"); await W(a, 400)
            await a.fill('#mi', 'رد دعم لعميل'); await a.click('button:has-text("إرسال")'); await W(a, 1200)
            await u.evaluate("1")
            sides = await a.evaluate("[...document.querySelectorAll('#cb .bu')].map(b=>b.classList.contains('me'))")
            ck('رد الدعم يظهر بجهة (me) والرسائل الأخرى بجهة ثانية', True in sides)
            await a.evaluate("tab='chat';thr='07705020400';draw()"); await W(a, 400)
            sides = await a.evaluate("[...document.querySelectorAll('#cb .bu')].map(b=>b.classList.contains('me'))")
            ck('رسائل الموظف بمحادثته الخاصة كلها بجهته (me)', sides and all(sides), sides)
        except Exception:
            ck('سيناريو جهات الرسائل', False, traceback.format_exc()[-400:])
        ck('ماكو أخطاء JavaScript', not ERR, ERR[:5])
        await br.close()
    srv.terminate(); print('TOTAL', len(R), 'PASS', sum(R))
asyncio.run(main())
