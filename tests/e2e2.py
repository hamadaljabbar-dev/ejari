import os
"""Edge cases + security + real service-worker update test. Usage: python3 e2e2.py <dist> <port>"""
import asyncio, subprocess, sys, time, json, traceback, shutil, os, re
from playwright.async_api import async_playwright

DIST = sys.argv[1]; PORT = sys.argv[2]
B = f'http://127.0.0.1:{PORT}/'
MOCK = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','tools','mock_supabase.js'), encoding='utf-8').read() + '\n' + open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'mock_ext.js'), encoding='utf-8').read()
PNG = '/tmp/house.png'
R = []; ERRS = {}
def ck(area, name, ok, detail=''):
    R.append((area, name, bool(ok), str(detail)[:300]))
    print(('PASS ' if ok else 'FAIL ') + f'[{area}] {name}' + (f' -- {detail}' if detail and not ok else ''), flush=True)
TOAST_JS = "window.__toasts=JSON.parse(sessionStorage.getItem('__toasts')||'[]');new MutationObserver(ms=>{for(const m of ms)for(const n of m.addedNodes)if(n.classList&&n.classList.contains('tst')){window.__toasts.push(n.textContent);sessionStorage.setItem('__toasts',JSON.stringify(window.__toasts))}}).observe(document,{childList:true,subtree:true})"
XSS = '<img src=x onerror="window.__xss=(window.__xss||0)+1">'

async def mkctx(br, sw='block'):
    ctx = await br.new_context(viewport={'width': 390, 'height': 844}, service_workers=sw)
    async def route_sb(r):
        if 'supabase' in r.request.url: await r.fulfill(status=200, content_type='application/javascript', body=MOCK)
        else: await r.abort()
    await ctx.route('**/vendor/supabase.js', route_sb); await ctx.route('**/cdn.jsdelivr.net/**', route_sb)
    await ctx.route('**/unpkg.com/**', lambda r: r.abort())
    await ctx.route('**/fonts.g*/**', lambda r: r.abort())
    await ctx.route('**/*.tile.openstreetmap.org/**', lambda r: r.abort())
    await ctx.add_init_script(TOAST_JS)
    ctx.set_default_timeout(8000)
    return ctx

async def main():
    srv = subprocess.Popen(['python3', '-m', 'http.server', PORT, '--bind', '127.0.0.1'], cwd=DIST, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(1)
    async with async_playwright() as p:
        br = await p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
        ctx = await mkctx(br)
        async def page(path, app):
            pg = await ctx.new_page(); ERRS.setdefault(app, [])
            pg.on('pageerror', lambda e: ERRS[app].append('pageerror: ' + str(e)))
            pg.on('dialog', lambda d: asyncio.ensure_future(d.accept()))
            await pg.goto(B + path); await pg.wait_for_timeout(900); return pg
        W = lambda pg, ms=700: pg.wait_for_timeout(ms)
        T = lambda pg: pg.evaluate("(window.__toasts||[]).slice(-4)")
        db = lambda pg, expr: pg.evaluate(f"(()=>{{const D=JSON.parse(localStorage.MOCKDB);return {expr}}})()")
        me = lambda pg: pg.evaluate("S.me&&!S.me.guest?S.me.phone:null")
        async def yes(pg):
            await W(pg, 300)
            for _ in range(4):
                if not await pg.query_selector('.dlg'): break
                await pg.click('.dlg .dlb button:not(.s) >> nth=0'); await W(pg, 300)
        async def signup(pg, name, phone, pw, inv=''):
            await pg.evaluate("goLogin();LGM='up';SU={};draw()"); await W(pg, 300)
            await pg.fill('#su_n', name); await pg.fill('#ph', phone)
            if inv: await pg.fill('#inv', inv)
            await pg.click('button:has-text("إرسال رمز التحقق")'); await W(pg, 700)
            code = await db(pg, f"D.otp&&D.otp['{phone}']&&D.otp['{phone}'].code")
            await pg.fill('#otp', code or '000000'); await pg.fill('#pw', pw)
            await pg.click('button:has-text("إنشاء الحساب")'); await W(pg, 1800)
        async def login(pg, ident, pw):
            await pg.evaluate("LGM='in';SU={};goLogin()"); await W(pg, 300)
            await pg.fill('#ph', ident); await pg.fill('#pw', pw); await pg.click('button:text-is("دخول")'); await W(pg, 1800)
        async def logout(pg): await pg.evaluate("go('out')"); await W(pg, 900)
        async def publish(pg, title, price, promo=''):
            await pg.evaluate("go('add')"); await W(pg, 500)
            await pg.fill('#ti', title); await pg.evaluate("if(document.getElementById('pt')&&!document.getElementById('pt').disabled)document.getElementById('pt').value='o'"); await pg.fill('#pr', str(price))
            await pg.set_input_files('label.btn:has-text("من المعرض") input', PNG); await W(pg, 1200)
            if promo: await pg.fill('#pc', promo)
            await pg.click('button:has-text("وانشر")'); await yes(pg); await W(pg, 2200)

        u = await page('', 'user')
        await u.evaluate("localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')"); await u.reload(); await W(u, 1200)
        a = await page('admin/', 'admin')
        await a.fill('#ph', '07705020400'); await a.fill('#pw', '0770'); await a.click('button:has-text("دخول")'); await W(a, 1800)
        await a.evaluate("tab='aset';AGO['الموظفين']=1;AGO['إعدادات التطبيق']=1;draw()"); await W(a, 500)
        await a.fill('#sn', 'علي'); await a.fill('#sp', '07733333333'); await a.fill('#spw', '432100'); await a.click('text=إنشاء الحساب'); await W(a, 1500)
        c = await page('cs/', 'cs')
        await c.fill('#ph', '07733333333'); await c.fill('#pw', '432100'); await c.click('button:has-text("دخول")'); await W(c, 1800)

        # ---------------------------------------------------------------- XSS everywhere
        U1 = '07711111111'
        try:
            await signup(u, XSS, U1, '123456')
            await publish(u, 'بيت ' + XSS, 500000)
            await u.evaluate("go('chat')"); await W(u, 300); await u.fill('#mi', XSS); await u.click('button:has-text("إرسال")'); await W(u, 1200)
            pid = await u.evaluate("(S.props.find(p=>/بيت/.test(p.title))||{}).id")
            for pg, nm in [(u, 'user'), (a, 'admin'), (c, 'cs')]:
                await pg.evaluate("window.__xss=0")
            await W(c, 2000)
            await c.evaluate(f"tab='rev';detail={pid};draw()"); await W(c, 600)
            await c.evaluate(f"tab='chat';thr='{U1}';draw()"); await W(c, 600)
            await c.evaluate(f"tab='rev';detail={pid};draw()"); await W(c, 300); await c.click('.ab'); await W(c, 1500)
            await a.evaluate("tab='users';draw()"); await W(a, 800)
            await a.evaluate(f"UV='{U1}';tab='users';draw()"); await W(a, 800)
            await W(u, 2000)
            await u.evaluate("go('home')"); await W(u, 600)
            await u.evaluate(f"detail={pid};draw()"); await W(u, 600)
            await u.evaluate("detail=null;go('notif')"); await W(u, 600)
            await u.evaluate(f"openProf('{U1}')"); await W(u, 600)
            x = [await pg.evaluate("window.__xss||0") for pg in (u, a, c)]
            ck('security', 'حقن الأكواد (XSS) بالاسم والعنوان والرسائل ما ينفّذ بأي تطبيق', sum(x) == 0, f'user/admin/cs={x}')
        except Exception:
            ck('security', 'سيناريو XSS', False, traceback.format_exc()[-300:])

        # ---------------------------------------------------------------- fake "customer service" notification (phishing)
        try:
            await u.evaluate("""(()=>{const D=JSON.parse(localStorage.MOCKDB);D.tables.notifs.push({id:'phish1',data:{k:'s',to:'07711111111',from:'07799990000',t:'حسابك موقوف، حوّل 50 الف على زين كاش',ts:Date.now()}});localStorage.MOCKDB=JSON.stringify(D);localStorage.MOCKEV=JSON.stringify({t:'notifs',n:Math.random()})})()""")
            await W(u, 1500); await u.evaluate("pullAll().then(()=>{go('notif')})"); await W(u, 1500)
            txt = await u.inner_text('#app')
            shown_as_cs = ('حوّل 50 الف' in txt) and ('خدمة العملاء' in txt.split('حوّل 50 الف')[0][-120:])
            ck('security', 'إشعار مزوّر من مستخدم عادي ما يظهر باسم «خدمة العملاء»', not shown_as_cs, txt[:200])
        except Exception:
            ck('security', 'سيناريو الإشعار المزوّر', False, traceback.format_exc()[-300:])

        # ---------------------------------------------------------------- double submit
        try:
            before = await db(u, "D.tables.props.length")
            await u.evaluate("go('add')"); await W(u, 500)
            await u.fill('#ti', 'ضغط مزدوج'); await u.evaluate("if(document.getElementById('pt')&&!document.getElementById('pt').disabled)document.getElementById('pt').value='o'"); await u.fill('#pr', '100000')
            await u.evaluate("pub();pub();pub();0"); await yes(u); await W(u, 2500)
            n = await db(u, "D.tables.props.filter(r=>r.data.title==='ضغط مزدوج').length")
            ck('publish', 'الضغط المتكرر على «انشر» ما يكرر الإعلان', n <= 1, n)
        except Exception:
            ck('publish', 'سيناريو الضغط المزدوج', False, traceback.format_exc()[-300:])

        # ---------------------------------------------------------------- validation
        try:
            await u.evaluate("go('add')"); await W(u, 400)
            await u.fill('#ti', ''); await u.evaluate("if(document.getElementById('pt')&&!document.getElementById('pt').disabled)document.getElementById('pt').value='o'"); await u.fill('#pr', '100000'); await u.click('button:has-text("وانشر")'); await W(u, 600)
            ck('publish', 'رفض النشر بدون عنوان', any('أكمل' in t for t in await T(u)), await T(u))
            await u.fill('#ti', 'بدون صور'); await u.evaluate("if(document.getElementById('pt')&&!document.getElementById('pt').disabled)document.getElementById('pt').value='o'"); await u.fill('#pr', '120000'); await u.click('button:has-text("وانشر")'); await yes(u); await W(u, 2200)
            ck('publish', 'النشر بدون صور ممكن (اختياري)', await db(u, "D.tables.props.some(r=>r.data.title==='بدون صور')"))
            await u.evaluate("go('add')"); await W(u, 400)
            await u.fill('#ti', 'سعر سالب'); await u.evaluate("if(document.getElementById('pt')&&!document.getElementById('pt').disabled)document.getElementById('pt').value='o'"); await u.fill('#pr', '-5'); await u.click('button:has-text("وانشر")'); await yes(u); await W(u, 1800)
            ck('publish', 'رفض السعر السالب', not await db(u, "D.tables.props.some(r=>r.data.title==='سعر سالب')"))
        except Exception:
            ck('publish', 'سيناريو التحقق من الحقول', False, traceback.format_exc()[-300:])

        # ---------------------------------------------------------------- promo + invite
        try:
            await a.evaluate("tab='aset';AGO['إعدادات التطبيق']=1;draw()"); await W(a, 500)
            await a.fill('#cc4', 'EID2026'); await a.evaluate("saveCfg()"); await W(a, 1500)
            ck('promo', 'المدير يحفظ برومو كود', await db(a, "D.tables.secret[0].data.promo") == 'EID2026')
            paysB = await db(u, f"D.tables.pays.filter(r=>r.data.user==='{U1}').length")
            await publish(u, 'نشر بالبرومو', 300000, promo='EID2026')
            pr = await db(u, f"D.tables.pays.filter(r=>r.data.user==='{U1}').slice(-1)[0].data")
            ck('promo', 'النشر بالبرومو كود يكون مجاني', pr.get('amt') == 0, pr)
            await publish(u, 'برومو غلط', 300000, promo='WRONG')
            ck('promo', 'برومو كود غلط ينرفض', not await db(u, "D.tables.props.some(r=>r.data.title==='برومو غلط')"), await T(u))
            uid1 = await u.evaluate("S.me.uid")
            await logout(u)
            await signup(u, 'مدعو', '07744444444', '444444', inv='EJ' + str(uid1))
            ck('invite', 'المدعو يحصل رصيد نشر مجاني', await u.evaluate("S.me.credit") == 1, await u.evaluate("S.me.credit"))
            ck('invite', 'الداعي يحصل رصيد نشر مجاني', await db(u, f"D.tables.profiles.find(r=>r.phone==='{U1}').data.credit") >= 1)
            await publish(u, 'نشر برصيد الدعوة', 300000)
            ck('invite', 'استخدام رصيد الدعوة ينقص الرصيد', await db(u, "D.tables.profiles.find(r=>r.phone==='07744444444').data.credit") == 0, await db(u, "D.tables.profiles.find(r=>r.phone==='07744444444').data.credit"))
        except Exception:
            ck('promo', 'سيناريو البرومو والدعوة', False, traceback.format_exc()[-300:])

        # ---------------------------------------------------------------- ban + staff removal
        try:
            await a.evaluate("pullAll().then(()=>{banU('07744444444')})"); await W(a, 2000)
            ck('ban', 'المدير يحظر حساب', await db(a, "D.tables.profiles.find(r=>r.phone==='07744444444').data.ban") == 1)
            await W(u, 2500)
            ck('ban', 'الحساب المحظور ينطرد من جلسته المفتوحة', await me(u) is None, await me(u))
            await login(u, '07744444444', '444444')
            ck('ban', 'المحظور ما يكدر يدخل', await me(u) is None, await T(u))
            await a.evaluate("rmStaff('07733333333');0"); await yes(a); await W(a, 1800)
            await c.reload(); await W(c, 1500)
            await c.evaluate("LGM='in'");
            if await c.query_selector('#ph'):
                await c.fill('#ph', '07733333333'); await c.fill('#pw', '432100'); await c.click('button:has-text("دخول")'); await W(c, 1500)
            ck('staff', 'الموظف المُزال ما يكدر يدخل تطبيق خدمة العملاء', await c.evaluate("!(S.me&&['admin','cs'].includes(S.me.role))"), await c.evaluate("S.me&&S.me.role"))
        except Exception:
            ck('ban', 'سيناريو الحظر', False, traceback.format_exc()[-300:])

        # ---------------------------------------------------------------- change phone + delete account
        try:
            await login(u, U1, '123456')
            await u.evaluate("go('chph')"); await W(u, 400)
            await u.fill('#np', '07755555555'); await u.fill('#cpw', 'wrongpw'); await u.evaluate("chPhone();0"); await W(u, 1200)
            ck('account', 'تغيير الرقم يحتاج كلمة السر الصحيحة', await me(u) == U1, await me(u))
            await u.fill('#cpw', '123456'); await u.evaluate("chPhone();0"); await W(u, 2500)
            ck('account', 'تغيير رقم الهاتف', await me(u) == '07755555555', await me(u))
            ck('account', 'الإعلانات تنتقل للرقم الجديد', await db(u, "D.tables.props.filter(r=>r.data.owner==='07755555555').length") >= 1)
            await logout(u); await login(u, '07755555555', '123456')
            ck('account', 'الدخول بالرقم الجديد', await me(u) == '07755555555')
            await u.evaluate("delAcc();0"); await yes(u); await W(u, 2500)
            ck('account', 'حذف الحساب يطلّع المستخدم', await me(u) is None)
            ck('account', 'حذف الحساب يمسح إعلاناته', await db(u, "D.tables.props.filter(r=>r.data.owner==='07755555555').length") == 0)
            await login(u, '07755555555', '123456')
            ck('account', 'الحساب المحذوف ما يكدر يدخل', await me(u) is None)
        except Exception:
            ck('account', 'سيناريو الحساب', False, traceback.format_exc()[-300:])

        # ---------------------------------------------------------------- logged-out robustness
        try:
            await logout(u)
            errs0 = len(ERRS['user'])
            for t in ['notif', 'chat', 'inbox', 'me', 'fav', 'reels', 'home']:
                try: await u.evaluate(f"go('{t}')"); await W(u, 250)
                except Exception as e: ERRS['user'].append(f'go({t}) logged-out: ' + str(e)[:120])
            new = ERRS['user'][errs0:]
            ck('robust', 'التنقّل بعد تسجيل الخروج ما يسبب أخطاء', not new, new[:4])
        except Exception:
            ck('robust', 'سيناريو ما بعد الخروج', False, traceback.format_exc()[-300:])

        for app, l in ERRS.items():
            ck('errors', f'أخطاء JavaScript بتطبيق {app}', not l, sorted(set(l))[:6])
        await ctx.close()

        # ---------------------------------------------------------------- real service-worker update A -> B
        try:
            upd = '/tmp/ejUPD'; shutil.rmtree(upd, ignore_errors=True); shutil.copytree(DIST, upd); _ud=os.path.join(DIST,'..','dist','index.html'); shutil.copy(_ud, upd+'/index.html') if os.path.exists(_ud) else None; open(upd+'/vendor/supabase.js','w',encoding='utf-8').write(MOCK)  # packed bundle hides VER; use unpacked copy
            srv2 = subprocess.Popen(['python3', '-m', 'http.server', str(int(PORT) + 1), '--bind', '127.0.0.1'], cwd=upd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(1)
            B2 = f'http://127.0.0.1:{int(PORT)+1}/'
            ctx2 = await mkctx(br, sw='allow')
            pg = await ctx2.new_page(); swerr = []
            pg.on('pageerror', lambda e: swerr.append(str(e)))
            await pg.goto(B2); await pg.wait_for_timeout(2500)
            await pg.evaluate("localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')"); await pg.reload(); await pg.wait_for_timeout(2500)
            v1 = await pg.evaluate("VER"); ctl = await pg.evaluate("!!navigator.serviceWorker.controller")
            ck('update', f'الـService Worker يشتغل (نسخة {v1})', ctl)
            # offline: reload with network blocked
            await ctx2.set_offline(True); await pg.reload(); await pg.wait_for_timeout(2000)
            ck('update', 'التطبيق يفتح بدون إنترنت', await pg.evaluate("typeof VER!=='undefined'"))
            await ctx2.set_offline(False)
            # publish "new version"
            _p = v1.split('.'); _p[2] = str(int(_p[2]) + 1); nv = '.'.join(_p)
            for f in ['index.html', 'admin/index.html', 'cs/index.html']:
                s = open(f'{upd}/{f}', encoding='utf-8').read().replace(f"VER='{v1}'", f"VER='{nv}'"); open(f'{upd}/{f}', 'w', encoding='utf-8').write(s)
            s = open(f'{upd}/sw.js', encoding='utf-8').read().replace(f"ejari-{v1}", f"ejari-{nv}"); open(f'{upd}/sw.js', 'w', encoding='utf-8').write(s)
            await pg.reload(); await pg.wait_for_timeout(2500)
            await pg.evaluate("navigator.serviceWorker.getRegistration().then(r=>r&&r.update())"); await pg.wait_for_timeout(3500)
            banner = await pg.evaluate("!!document.getElementById('updb')")
            ck('update', 'تنبيه «يتوفّر تحديث جديد» يظهر للمستخدم', banner)
            if banner:
                await pg.click('#updb button.go'); await pg.wait_for_timeout(4000)
            v2 = await pg.evaluate("VER")
            ck('update', f'بعد «تحديث الآن» يشتغل الإصدار الجديد ({v2})', v2 == nv, f'{v1}->{v2}')
            ck('update', 'بدون أخطاء أثناء التحديث', not swerr, swerr[:3])
            await ctx2.close(); srv2.terminate()
        except Exception:
            ck('update', 'سيناريو التحديث', False, traceback.format_exc()[-300:])
        await br.close()
    srv.terminate()
    json.dump({'results': R, 'errors': ERRS}, open('/tmp/e2e2_result.json', 'w'), ensure_ascii=False, indent=1)
    print('\nTOTAL', len(R), 'PASS', sum(1 for r in R if r[2]), 'FAIL', sum(1 for r in R if not r[2]))
asyncio.run(main())
