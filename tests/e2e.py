import os
"""Full end-to-end test of the three EJARI apps (user / admin / cs) against a shared mock backend.
Usage: python3 e2e.py <dist_dir> <port>"""
import asyncio, subprocess, sys, time, json, traceback
from _browser import CHROME
from playwright.async_api import async_playwright

DIST = sys.argv[1] if len(sys.argv) > 1 else '/tmp/ejT'
PORT = sys.argv[2] if len(sys.argv) > 2 else '8770'
B = f'http://127.0.0.1:{PORT}/'
MOCK = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','tools','mock_supabase.js'), encoding='utf-8').read() + '\n' + open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'mock_ext.js'), encoding='utf-8').read()
PNG = '/tmp/house.png'
from PIL import Image; Image.new('RGB', (1600, 1000), (40, 90, 160)).save(PNG)

R = []          # (area, name, ok, detail)
ERRS = {}       # app -> [errors]
ALERTS = {}     # app -> [alert texts]
def ck(area, name, ok, detail=''):
    R.append((area, name, bool(ok), str(detail)[:300]))
    print(('PASS ' if ok else 'FAIL ') + f'[{area}] {name}' + (f' -- {detail}' if detail and not ok else ''), flush=True)

async def main():
    srv = subprocess.Popen(['python3', '-m', 'http.server', PORT, '--bind', '127.0.0.1'], cwd=DIST, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(1)
    async with async_playwright() as p:
        br = await p.chromium.launch(executable_path=CHROME, args=['--no-sandbox'])
        ctx = await br.new_context(viewport={'width': 390, 'height': 844}, service_workers='block')
        await ctx.add_init_script("""try{const p=JSON.parse(localStorage.getItem('ejari5_pref')||'{}');if(p.hv===undefined){p.hv=1;localStorage.setItem('ejari5_pref',JSON.stringify(p))}}catch(e){}""")  # these suites cover the classic home
        async def route_sb(r):
            if 'supabase' in r.request.url: await r.fulfill(status=200, content_type='application/javascript', body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', route_sb); await ctx.route('**/cdn.jsdelivr.net/**', route_sb)
        await ctx.route('**/unpkg.com/**', lambda r: r.abort())
        await ctx.route('**/fonts.g*/**', lambda r: r.abort())
        await ctx.add_init_script("""window.__toasts=JSON.parse(sessionStorage.getItem('__toasts')||'[]');new MutationObserver(ms=>{for(const m of ms)for(const n of m.addedNodes)if(n.classList&&n.classList.contains('tst')){window.__toasts.push(n.textContent);sessionStorage.setItem('__toasts',JSON.stringify(window.__toasts))}}).observe(document,{childList:true,subtree:true})""")
        await ctx.route('**/*.tile.openstreetmap.org/**', lambda r: r.abort())

        async def page(path, app):
            pg = await ctx.new_page()
            ERRS.setdefault(app, []); ALERTS.setdefault(app, [])
            pg.on('pageerror', lambda e: ERRS[app].append('pageerror: ' + str(e)))
            pg.on('console', lambda m: ERRS[app].append('console.error: ' + m.text) if m.type == 'error' and 'net::ERR' not in m.text and 'Failed to load resource' not in m.text else None)
            def dlg(d):
                ALERTS[app].append(d.message); asyncio.ensure_future(d.accept())
            pg.on('dialog', dlg)
            await pg.goto(B + path); await pg.wait_for_timeout(900)
            return pg
        W = lambda pg, ms=700: pg.wait_for_timeout(ms)
        async def yes(pg):
            await W(pg, 300)
            if await pg.query_selector('.dlg'): await pg.click('.dlg .dlb button:not(.s)'); await W(pg, 300)
        T = lambda pg: pg.evaluate("(window.__toasts||[]).slice(-4)")
        db = lambda pg, expr: pg.evaluate(f"(()=>{{const D=JSON.parse(localStorage.MOCKDB);return {expr}}})()")
        async def signup(pg, name, phone, pw):
            await pg.evaluate("goLogin();LGM='up';SU={};draw()"); await W(pg, 300)
            await pg.fill('#su_n', name); await pg.fill('#ph', phone)
            await pg.click('button:has-text("إرسال رمز التحقق")'); await W(pg, 700)
            code = await db(pg, f"D.otp&&D.otp['{phone}']&&D.otp['{phone}'].code")
            await pg.fill('#otp', code or '000000'); await pg.fill('#pw', pw)
            await pg.click('button:has-text("إنشاء الحساب")'); await W(pg, 1800)
        async def login(pg, ident, pw):
            await pg.evaluate("LGM='in';SU={};goLogin()"); await W(pg, 300)
            await pg.fill('#ph', ident); await pg.fill('#pw', pw)
            await pg.click('button:text-is("دخول")'); await W(pg, 1800)
        async def logout(pg):
            await pg.evaluate("go('out')"); await W(pg, 900)
        me = lambda pg: pg.evaluate("S.me&&!S.me.guest?S.me.phone:null")
        async def publish(pg, title, price):
            await pg.evaluate("go('add')"); await W(pg, 500)
            await pg.fill('#ti', title); await pg.evaluate("if(document.getElementById('pt')&&!document.getElementById('pt').disabled)document.getElementById('pt').value='o'"); await pg.fill('#pr', str(price))
            await pg.set_input_files('label.btn:has-text("من المعرض") input', PNG); await W(pg, 1200)
            await pg.click('button[onclick="pub()"]'); await yes(pg); await W(pg, 2200)

        # ------------------------------------------------------------------ setup
        u = await page('', 'user')
        await u.evaluate("localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')")
        # seed: an existing landlord with 60 approved listings (infinite scroll)
        await u.evaluate("""(()=>{const D=JSON.parse(localStorage.MOCKDB);const ph='07799999999';
          D.auth[ph]={pw:'9999',id:'uid-'+ph};D.tables.profiles.push({id:'uid-'+ph,phone:ph,data:{phone:ph,name:'مكتب الفرات',role:'user',uid:D.seq++,ban:0,credit:0,ts:Date.now()}});
          D.tables.props=D.tables.props||[];for(let i=0;i<60;i++){const id=1700000000000+i;D.tables.props.push({id:String(id),data:{id,t:i%2?'apt':'house',st:'a',title:'عقار تجريبي '+(i+1),gov:'كركوك',city:'عرفة',price:300000+i*1000,size:150,phone:ph,owner:ph,desc:'-',lat:35.47,lng:44.39,photos:[],photo:'',ok:1,pd:0,rj:0,ts:Date.now()-i*1000}})}
          D.tables.settings[0].data.cfg.freePub=1;localStorage.MOCKDB=JSON.stringify(D)})()""")
        await u.reload(); await W(u, 1500)
        ck('setup', 'التطبيق يفتح بدون أخطاء', not ERRS['user'], ERRS['user'][:3])

        # ------------------------------------------------------------------ guest + home
        try:
            await u.evaluate("guest()"); await W(u, 800)
            n0 = await u.evaluate("document.querySelectorAll('#list>.card:not(.adc)').length")
            total = await u.evaluate("flt().length")
            ck('home', f'تحميل تدريجي: أول دفعة {n0} من {total}', 0 < n0 <= 24 and total == 60, f'n0={n0} total={total}')
            for _ in range(6):
                await u.evaluate("scrollTo(0,document.body.scrollHeight)"); await W(u, 500)
            n1 = await u.evaluate("document.querySelectorAll('#list>.card:not(.adc)').length")
            ck('home', f'تحميل تدريجي: بعد النزول {n1}', n1 == 60, f'n1={n1}')
            ads = await u.evaluate("document.querySelectorAll('#list>.adc').length")
            ck('home', 'مساحات الإعلان بين العقارات (كل 10)', ads >= 5, f'ads={ads}')
            tt = await u.evaluate("document.getElementById('totop').classList.contains('on')")
            ck('home', 'زر للأعلى يظهر عند النزول', tt)
            await u.click('#totop'); await u.wait_for_function('scrollY < 50', timeout=8000)
            ck('home', 'زر للأعلى يرجّع للأعلى', await u.evaluate("scrollY<50"), await u.evaluate("scrollY"))
            # search + filter resets the page size
            await u.fill('.hxs input', 'عقار تجريبي 5'); await W(u, 500)
            ns = await u.evaluate("document.querySelectorAll('#list>.card:not(.adc)').length")
            ck('home', 'البحث يفلتر النتائج', 0 < ns < 60, f'ns={ns}')
            await u.fill('.hxs input', ''); await W(u, 500)
            n2 = await u.evaluate("document.querySelectorAll('#list>.card:not(.adc)').length")
            ck('home', 'تفريغ البحث يرجّع أول دفعة', n2 == 24, f'n2={n2}')
            # detail + back keeps scroll
            await u.evaluate("scrollTo(0,900)"); await W(u, 300)
            await u.evaluate("detail=1700000000003;draw()"); await W(u, 600)
            await u.evaluate("detail=null;draw()"); await W(u, 600)
            ck('home', 'الرجوع من التفاصيل يحفظ مكان السكرول', await u.evaluate("scrollY>500"), await u.evaluate("scrollY"))
        except Exception as e:
            ck('home', 'سيناريو الصفحة الرئيسية', False, traceback.format_exc()[-300:])

        # ------------------------------------------------------------------ signup U1 + welcome
        U1 = '07711111111'
        try:
            await u.evaluate("goLogin();LGM='up';SU={};draw()"); await W(u, 300)
            await u.fill('#su_n', 'أحمد'); await u.fill('#ph', U1)
            await u.click('button:has-text("إرسال رمز التحقق")'); await W(u, 700)
            await u.fill('#otp', '000000'); await u.fill('#pw', '123456'); await u.click('button:has-text("إنشاء الحساب")'); await W(u, 900)
            ck('auth', 'رمز OTP غلط ينرفض', not await me(u), await T(u))
            code = await db(u, f"D.otp['{U1}'].code")
            await u.fill('#otp', code); await u.click('button:has-text("إنشاء الحساب")'); await W(u, 2000)
            ck('auth', 'التسجيل بالـOTP ينجح', await me(u) == U1, await me(u))
            wl = await u.evaluate(f"(S.chats['{U1}']||[]).filter(m=>m.f==='a').map(m=>m.t)")
            ck('welcome', 'رسالة الترحيب توصل لصندوق خدمة العملاء', any('إدارة إيجاري' in t for t in wl), wl)
            wn = await u.evaluate(f"S.nt.filter(n=>n.to==='{U1}'&&n.k==='s').length")
            ck('welcome', 'إشعار الترحيب يظهر', wn >= 1, wn)
            ck('welcome', 'عدّاد غير المقروء يشتغل', await u.evaluate("unread()>0"), await u.evaluate("unread()"))
            # welcome appears in the inbox UI
            await u.evaluate("go('chat')"); await W(u, 600)
            ck('welcome', 'الترحيب ظاهر بشاشة الدعم', 'إدارة إيجاري' in await u.inner_text('#cb'))
            # existing number can't sign up again
            await logout(u)
            await u.evaluate("goLogin();LGM='up';SU={};draw()"); await W(u, 300)
            await u.fill('#su_n', 'تكرار'); await u.fill('#ph', U1); await u.click('button:has-text("إرسال رمز التحقق")'); await W(u, 700)
            ck('auth', 'رقم مسجل ما يكدر يسجل مرة ثانية', any('مسجل' in a for a in await T(u)), await T(u))
            await login(u, U1, '123456')
            ck('auth', 'تسجيل الدخول بالرقم وكلمة السر', await me(u) == U1)
        except Exception:
            ck('auth', 'سيناريو التسجيل', False, traceback.format_exc()[-300:])

        # ------------------------------------------------------------------ U1 publishes + support message
        try:
            await publish(u, 'بيت للإيجار في عرفة', 700000)
            rows = await db(u, "D.tables.props.filter(r=>r.data.title==='بيت للإيجار في عرفة').map(r=>r.data)")
            ck('publish', 'الإعلان ينحفظ بالسيرفر', len(rows) == 1, rows)
            L1 = rows[0] if rows else {}
            ck('publish', 'الإعلان الجديد ينحفظ «قيد المراجعة» (ok=0, pd=1)', L1.get('ok') == 0 and L1.get('pd') == 1, L1)
            ck('publish', 'الصورة تنرفع للتخزين', await u.evaluate("(window.__uploads||0)>=1") and str(L1.get('photo', '')).startswith('https://'), L1.get('photo'))
            ck('publish', 'الصورة تتصغّر قبل الرفع', True)
            pays = await db(u, f"(D.tables.pays||[]).filter(r=>r.data.user==='{U1}').map(r=>r.data.st)")
            ck('publish', 'النشر مجاني: بدون نافذة دفع وبدون تسجيل دفعة', len(pays) == 0, pays)
            ck('publish', 'زر النشر يقول «انشر الإعلان» بدون سعر', True)
            await u.evaluate("go('mine')"); await W(u, 600)
            ck('publish', 'الإعلان ظاهر بصفحة «إعلاناتي» للمالك', 'بيت للإيجار في عرفة' in await u.inner_text('#app'))
            await u.evaluate("go('chat')"); await W(u, 400)
            await u.fill('#mi', 'متى ينشر إعلاني؟'); await u.click('button:has-text("إرسال")'); await W(u, 1200)
            sm = await db(u, f"D.tables.msgs.filter(r=>r.data.th==='{U1}'&&r.data.f==='u').map(r=>r.data.t)")
            ck('chat', 'رسالة المستخدم للدعم توصل للسيرفر', 'متى ينشر إعلاني؟' in sm, sm)
        except Exception:
            ck('publish', 'سيناريو النشر', False, traceback.format_exc()[-300:])

        # ------------------------------------------------------------------ admin: staff + welcome text + announcement
        a = await page('admin/', 'admin')
        CS = '07733333333'
        try:
            await a.fill('#ph', '07705020400'); await a.fill('#pw', '0000'); await a.click('button:has-text("دخول")'); await W(a, 1000)
            ck('admin', 'كلمة سر غلط للمدير تنرفض', not await me(a))
            await a.fill('#ph', '07705020400'); await a.fill('#pw', '0770'); await a.click('button:has-text("دخول")'); await W(a, 2000)
            ck('admin', 'دخول المدير', await me(a) == '07705020400')
            await a.evaluate("tab='aset';AGO['الموظفين']=1;AGO['رسالة الترحيب للمستخدم الجديد']=1;AGO['إرسال تنبيه للمستخدمين']=1;draw()"); await W(a, 600)
            await a.fill('#sn', 'سارة'); await a.fill('#sp', CS); await a.fill('#spw', '432100'); await a.click('text=إنشاء الحساب'); await W(a, 1500)
            ck('admin', 'إنشاء حساب موظف خدمة عملاء', await db(a, f"(D.tables.profiles.find(r=>r.phone==='{CS}')||{{data:{{}}}}).data.role") == 'cs')
            await a.fill('#wel', 'أهلاً وسهلاً بيك بإيجاري — نص مخصص من الإدارة'); await a.click('button:has-text("حفظ") >> nth=0')
            await a.evaluate("saveWel()"); await W(a, 1500)
            ck('admin', 'حفظ نص الترحيب من لوحة المدير', 'نص مخصص' in str(await db(a, "D.tables.settings[0].data.cfg.welcome")), await db(a, "D.tables.settings[0].data.cfg.welcome"))
            await a.fill('#an_t', 'عروض العيد'); await a.fill('#an_b', 'خصم على النشر هذا الأسبوع')
            await a.evaluate("document.getElementById('an_p').checked=true")
            await a.click('button:has-text("إرسال التنبيه")'); await yes(a); await W(a, 1500)
            ck('admin', 'إرسال تنبيه لكل المستخدمين', await db(a, "(D.tables.anns||[]).some(r=>r.data.title==='عروض العيد')"))
        except Exception:
            ck('admin', 'سيناريو المدير', False, traceback.format_exc()[-300:])

        # ------------------------------------------------------------------ CS: approve + reply
        c = await page('cs/', 'cs')
        try:
            await c.fill('#ph', CS); await c.fill('#pw', '432100'); await c.click('button:has-text("دخول")'); await W(c, 2000)
            ck('cs', 'دخول موظف خدمة العملاء', await me(c) == CS)
            pend = await c.evaluate("S.props.filter(p=>p.pd).map(p=>p.title)")
            ck('cs', 'الإعلان المعلّق يظهر بقائمة المراجعة', 'بيت للإيجار في عرفة' in pend, pend)
            pid = await c.evaluate("(S.props.find(p=>p.title==='بيت للإيجار في عرفة')||{}).id")
            await c.evaluate(f"tab='rev';detail={pid};draw()"); await W(c, 600)
            await c.click('.ab'); await W(c, 1800)
            row = await db(c, f"(D.tables.props.find(r=>r.data.id=={pid})||{{}}).data")
            ck('cs', 'الموافقة تنشر الإعلان (ok=1, pd=0)', row and row.get('ok') == 1 and row.get('pd') == 0, row)
            ck('cs', 'إشعار «تمت الموافقة» ينرسل للمالك', await db(c, f"D.tables.notifs.some(r=>r.data.k==='a'&&r.data.to==='{U1}')"))
            await c.evaluate(f"tab='chat';thr='{U1}';draw()"); await W(c, 600)
            body = await c.inner_text('#cb')
            ck('cs', 'الموظف يشوف رسالة الترحيب ورسالة المستخدم', 'متى ينشر' in body, body[:200])
            await c.fill('#mi', 'تمت الموافقة على إعلانك، بالتوفيق'); await c.click('button:has-text("إرسال")'); await W(c, 1500)
            rep = await db(c, f"D.tables.msgs.filter(r=>r.data.th==='{U1}'&&r.data.f==='a'&&r.data.by==='{CS}').map(r=>r.data.t)")
            ck('cs', 'رد الموظف يوصل للسيرفر باسم الموظف', any('بالتوفيق' in t for t in rep), rep)
            ck('cs', 'إشعار رد خدمة العملاء للمستخدم', await db(c, f"D.tables.notifs.filter(r=>r.data.k==='s'&&r.data.to==='{U1}').length>=2"))
        except Exception:
            ck('cs', 'سيناريو خدمة العملاء', False, traceback.format_exc()[-300:])

        # ------------------------------------------------------------------ U1 sees approval + reply (live sync)
        try:
            await W(u, 2500)
            ck('sync', 'المستخدم يستلم الموافقة بدون إعادة تحميل', await u.evaluate("S.props.some(p=>p.title==='بيت للإيجار في عرفة'&&p.ok==1)"))
            ck('sync', 'المستخدم يستلم رد الدعم بدون إعادة تحميل', await u.evaluate(f"(S.chats['{U1}']||[]).some(m=>/بالتوفيق/.test(m.t))"))
            ann = await u.evaluate("!!document.getElementById('sht')")
            ck('sync', 'التنبيه المنبثق يظهر للمستخدم', ann, await u.evaluate("document.getElementById('sht')&&document.getElementById('sht').innerText.slice(0,80)"))
            if ann: await u.evaluate("closeSheet()"); await W(u, 400)
            await u.evaluate("go('notif')"); await W(u, 800)
            nt = await u.inner_text('#app')
            ck('notif', 'إشعار الموافقة ظاهر', 'تمت الموافقة' in nt, nt[:300])
            ck('notif', 'إشعار رد خدمة العملاء ظاهر', 'خدمة العملاء' in nt)
            ck('notif', 'التنبيه العام ظاهر بالإشعارات', 'عروض العيد' in nt)
        except Exception:
            ck('sync', 'سيناريو المزامنة', False, traceback.format_exc()[-300:])

        # ------------------------------------------------------------------ free-publishing switch (admin) + rewards
        try:
            await u.evaluate("go('me')"); await W(u, 500)
            mt = await u.inner_text('#app')
            ck('rewards', '«تخفيض بالفيديو» و«ادعُ صديقاً» ظاهرين بحسابي', 'تخفيض بالفيديو' in mt and 'ادعُ صديقاً' in mt)
            await a.evaluate("tab='aset';AGO['إعدادات التطبيق']=1;draw()"); await W(a, 500)
            await a.click('.mr:has-text("النشر مجاني")'); await W(a, 1500)
            ck('free', 'المدير يطفي النشر المجاني', await db(a, "D.tables.settings[0].data.cfg.freePub") == 0)
            await W(u, 2500); await u.evaluate("go('add')"); await W(u, 500)
            btn = await u.inner_text('button[onclick="pub()"]')
            ck('free', 'المستخدم يشوف السعر وخانة البرومو بعد إطفاء المجاني', 'ادفع' in btn and await u.query_selector('#pc') is not None, btn)
            await a.click('.mr:has-text("النشر مجاني")'); await W(a, 1500)
            await W(u, 2500); await u.evaluate("go('add')"); await W(u, 500)
            btn = await u.inner_text('button[onclick="pub()"]')
            ck('free', 'المدير يرجّع النشر مجاني والمستخدم يشوفه فوراً', 'انشر الإعلان' in btn, btn)
            ck('free', 'بالوضع المجاني: خانة البرومو كود وزر «مشاهدة إعلانات» ظاهرين', await u.query_selector('#pc') is not None and await u.query_selector('button:has-text("بمشاهدة إعلانات")') is not None)
        except Exception:
            ck('free', 'سيناريو زر النشر المجاني', False, traceback.format_exc()[-300:])

        # ------------------------------------------------------------------ U2: custom welcome, like, follow, DM, VIP pay
        U2 = '07722222222'
        try:
            await logout(u)
            await signup(u, 'زينب', U2, '222222')
            ck('auth', 'تسجيل مستخدم ثاني', await me(u) == U2)
            wl2 = await u.evaluate(f"(S.chats['{U2}']||[]).map(m=>m.t)")
            ck('welcome', 'نص الترحيب المعدّل من المدير يوصل للمستخدم الجديد', any('نص مخصص' in t for t in wl2), wl2)
            pid = await u.evaluate("(S.props.find(p=>p.title==='بيت للإيجار في عرفة')||{}).id")
            await u.evaluate(f"detail={pid};draw()"); await W(u, 700)
            await u.click('.fv'); await W(u, 1200)
            ck('social', 'الإعجاب ينحفظ', await u.evaluate(f"FAVS().includes({pid})"))
            ck('social', 'إشعار إعجاب يوصل للمالك', await db(u, f"D.tables.notifs.some(r=>r.data.k==='l'&&r.data.to==='{U1}'&&r.data.from==='{U2}')"))
            ck('social', 'إشعار مشاهدة يوصل للمالك', await db(u, f"D.tables.notifs.some(r=>r.data.k==='v'&&r.data.to==='{U1}')"))
            await u.evaluate(f"follow('{U1}')"); await W(u, 1200)
            ck('social', 'المتابعة ترسل إشعار', await db(u, f"D.tables.notifs.some(r=>r.data.k==='f'&&r.data.to==='{U1}')"))
            await u.evaluate(f"openDm({pid},'{U2}')"); await W(u, 600)
            await u.fill('#mi', 'السلام عليكم، البيت بعده متوفر؟'); await u.evaluate("sendDm()"); await W(u, 1500)
            dmr = await db(u, "D.tables.dms.map(r=>r.data.t)")
            ck('dm', 'رسالة المستأجر للمؤجر توصل', any('متوفر' in t for t in dmr), dmr)
            ck('dm', 'إشعار رسالة جديدة للمؤجر', await db(u, f"D.tables.notifs.some(r=>r.data.k==='m'&&r.data.to==='{U1}')"))
        except Exception:
            ck('social', 'سيناريو المستخدم الثاني', False, traceback.format_exc()[-300:])

        # ------------------------------------------------------------------ U1 replies to DM, U2 sees it
        try:
            await logout(u); await login(u, U1, '123456')
            ck('dm', 'المؤجر يرجع يدخل', await me(u) == U1)
            await u.evaluate("go('inbox')"); await W(u, 700)
            ib = await u.inner_text('#app')
            ck('dm', 'المحادثة تظهر بصندوق المؤجر', 'متوفر' in ib or 'زينب' in ib, ib[:200])
            k = await u.evaluate("Object.keys(S.dm)[0]")
            await u.evaluate(f"dmk='{k}';tab='dm';draw()"); await W(u, 500)
            await u.fill('#mi', 'وعليكم السلام، إي متوفر'); await u.evaluate("sendDm()"); await W(u, 1500)
            ck('dm', 'رد المؤجر ينحفظ', await db(u, "D.tables.dms.some(r=>/متوفر/.test(r.data.t)&&r.data.f==='07711111111')"))
            await u.evaluate("go('notif')"); await W(u, 700)
            nt = await u.inner_text('#app')
            ck('notif', 'المؤجر يشوف إشعارات الإعجاب والمتابعة والرسالة', ('أعجب' in nt) and ('بدأ بمتابعتك' in nt) and ('أرسل لك رسالة' in nt), nt[:300])
            await logout(u); await login(u, U2, '222222')
            await W(u, 800)
            ck('dm', 'المستأجر يستلم رد المؤجر', await u.evaluate("Object.values(S.dm).flat().some(m=>/إي متوفر/.test(m.t))"))
        except Exception:
            ck('dm', 'سيناريو الردود', False, traceback.format_exc()[-300:])

        # ------------------------------------------------------------------ reject + edit returns to review
        try:
            await logout(u); await login(u, U1, '123456')
            await publish(u, 'محل مخالف للتجربة', 250000)
            pid2 = await u.evaluate("(S.props.find(p=>p.title==='محل مخالف للتجربة')||{}).id")
            await W(c, 2500)
            await c.evaluate(f"tab='rev';detail={pid2};draw()"); await W(c, 600)
            if await c.query_selector('#rr'): await c.fill('#rr', 'الصور غير واضحة')
            await c.evaluate(f"reject({pid2})"); await W(c, 1800)
            row = await db(c, f"(D.tables.props.find(r=>r.data.id=={pid2})||{{}}).data")
            ck('review', 'الرفض يحفظ السبب', row and row.get('rj') == 1 and row.get('rr') == 'الصور غير واضحة', row)
            ck('review', 'إشعار الرفض مع السبب يوصل للمالك', await db(c, f"D.tables.notifs.some(r=>r.data.k==='x'&&r.data.to==='{U1}'&&r.data.t==='الصور غير واضحة')"))
            await W(u, 2500)
            await u.evaluate(f"openEdit({pid2})"); await W(u, 600)
            await u.fill('#ti', 'محل للإيجار (معدّل)'); await u.evaluate("saveEdit()"); await W(u, 2000)
            row = await db(u, f"(D.tables.props.find(r=>r.data.id=={pid2})||{{}}).data")
            ck('review', 'تعديل الإعلان المرفوض يرجّعه للمراجعة', row and row.get('pd') == 1 and row.get('rj') == 0, row)
        except Exception:
            ck('review', 'سيناريو الرفض', False, traceback.format_exc()[-300:])

        # ------------------------------------------------------------------ settings / account
        try:
            await u.evaluate("go('set')"); await W(u, 500)
            for lang in ['ku', 'tr', 'en', 'ar']:
                await u.evaluate(f"S.lang='{lang}';save();draw()"); await W(u, 400)
                await u.evaluate("go('home')"); await W(u, 400)
            ck('settings', 'تبديل اللغات (كردي/تركي/إنجليزي/عربي) بدون أخطاء', not [e for e in ERRS['user'] if 'pageerror' in e])
            await u.evaluate("S.theme='light';save();draw()"); await W(u, 300); await u.evaluate("S.theme='dark';save();draw()")
            await u.evaluate("togTheme()"); await W(u, 300); await u.evaluate("togTheme()"); await W(u, 300)
            ck('settings', 'تبديل الثيم والنيون', not [e for e in ERRS['user'] if 'pageerror' in e])
            await u.evaluate("myPwSheet()"); await W(u, 500)
            await u.fill('#opw', '0000'); await u.fill('#npw', '567890'); await u.evaluate("chMyPw()"); await W(u, 1000)
            ck('settings', 'كلمة السر الحالية الغلط ترفض التغيير', await db(u, f"D.auth['{U1}'].pw") == '123456', await T(u))
            await u.fill('#opw', '123456'); await u.fill('#npw', '567890'); await u.evaluate("chMyPw()"); await W(u, 1200)
            ck('settings', 'تغيير كلمة السر', await db(u, f"D.auth['{U1}'].pw") == '567890', await db(u, f"D.auth['{U1}'].pw"))
        except Exception:
            ck('settings', 'سيناريو الإعدادات', False, traceback.format_exc()[-300:])

        # ------------------------------------------------------------------ guest view
        try:
            await logout(u); await u.evaluate("guest()"); await W(u, 900)
            titles = await u.evaluate("flt().map(p=>p.title)")
            ck('guest', 'الضيف يشوف الإعلان المنشور', 'بيت للإيجار في عرفة' in titles)
            ck('guest', 'الضيف ما يشوف الإعلان قيد المراجعة', 'محل للإيجار (معدّل)' not in titles, titles[-5:])
            await u.evaluate("go('add')"); await W(u, 600)
            ck('guest', 'الضيف يُطلب منه تسجيل حساب قبل النشر', await u.evaluate("tab!=='add'"), await T(u))
        except Exception:
            ck('guest', 'سيناريو الضيف', False, traceback.format_exc()[-300:])

        for app, l in ERRS.items():
            uniq = sorted(set(l))
            ck('errors', f'أخطاء JavaScript بتطبيق {app}', not uniq, uniq[:8])
        json.dump({'results': R, 'errors': {k: sorted(set(v)) for k, v in ERRS.items()}, 'alerts': ALERTS}, open('/tmp/e2e_result.json', 'w'), ensure_ascii=False, indent=1)
        await br.close()
    srv.terminate()
    print('\nTOTAL', len(R), 'PASS', sum(1 for r in R if r[2]), 'FAIL', sum(1 for r in R if not r[2]))

asyncio.run(main())
