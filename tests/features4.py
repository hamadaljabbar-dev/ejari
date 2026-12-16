import os
"""v3.9.24: private family listing, services, maintenance mode, promo keep"""
import subprocess, sys, time, traceback
from _browser import CHROME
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
        br = await p.chromium.launch(executable_path=CHROME, args=['--no-sandbox'])
        ctx = await br.new_context(viewport={'width': 390, 'height': 844}, service_workers='block')
        async def rsb(r):
            if 'supabase' in r.request.url: await r.fulfill(status=200, content_type='application/javascript', body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb); await ctx.route('**/fonts.g*/**', lambda r: r.abort()); await ctx.route('**/unpkg.com/**', lambda r: r.abort())
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        async def page(path):
            pg = await ctx.new_page(); pg.on('pageerror', lambda e: ERR.append(path + ': ' + str(e)))
            await pg.goto(B + path); await pg.wait_for_timeout(900); return pg
        W = lambda pg, ms=700: pg.wait_for_timeout(ms)
        db = lambda pg, expr: pg.evaluate(f"(()=>{{const D=JSON.parse(localStorage.MOCKDB);return {expr}}})()")
        async def login(pg, ph, pw):
            await pg.evaluate("LGM='in';SU={};goLogin&&goLogin()"); await W(pg, 300)
            await pg.fill('#ph', ph); await pg.fill('#pw', pw); await pg.click('button:text-is("دخول")'); await W(pg, 1800)
        u = await page('')
        await u.evaluate(f"""(()=>{{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1');const D=JSON.parse(localStorage.MOCKDB);
          for(const [ph,pw,n] of [['{OWN}','9999','مكتب الفرات'],['{U}','1234','علي']]){{D.auth[ph]={{pw,id:'uid-'+ph}};D.tables.profiles.push({{id:'uid-'+ph,phone:ph,data:{{phone:ph,name:n,role:'user',uid:D.seq++,ban:0,credit:0,ts:Date.now()}}}})}}
          D.tables.props=[{{id:'1700000000000',data:{{id:1700000000000,t:'house',st:'a',title:'بيت عائلي',gov:'كركوك',city:'عرفة',price:400000,size:200,phone:'',pv:1,mm:5,mi:1,owner:'{OWN}',desc:'-',lat:35.47,lng:44.39,photos:[],photo:'',ok:1,pd:0,rj:0,ts:Date.now()}}}}];
          localStorage.MOCKDB=JSON.stringify(D)}})()""")
        await u.reload(); await W(u, 1200)
        try:
            await login(u, U, '1234')
            await u.evaluate("detail=1700000000000;draw()"); await W(u, 500)
            txt = await u.evaluate("document.body.innerText")
            ck('العقار الخاص: زر قدّم طلب', 'قدّم طلب' in txt)
            ck('العقار الخاص: لا اتصال ولا واتساب', 'اتصال' not in await u.evaluate("document.querySelector('.act').innerText") and not await u.query_selector('.act a[href^="tel:"]') and not await u.query_selector('.act a[href*="wa.me"]'))
            await u.click('.act button:has-text("قدّم طلب")'); await W(u, 500)
            await u.fill('#ap_f', '3'); await u.fill('#ap_j', 'معلم'); await u.select_option('#ap_s', '2')
            await u.click('#sht button:has-text("إرسال الطلب")'); await W(u, 400)
            ck('يرفض بدون موافقة', not await db(u, "(D.tables.apps||[]).length"))
            await u.fill('#ap_n', 'علي'); await u.check('#ap_c'); await u.click('#sht button:has-text("إرسال الطلب")'); await W(u, 1500)
            ap = await db(u, "(D.tables.apps||[]).map(r=>r.data)")
            ck('الطلب انحفظ مع المؤجر', len(ap)==1 and ap[0]['lo']==OWN and ap[0]['u']==U and ap[0]['fam']==3, ap)
            ck('إشعار للمؤجر', await db(u, "(D.tables.notifs||[]).some(r=>r.data.k==='ap'&&r.data.to==='%s')" % OWN))
            ck('رقم وهوية صاحب العائلة الخاصة مخفية عن المتقدم', await u.evaluate("(()=>{const p=S.props.find(x=>x.id==1700000000000);return !!p&&!p.owner&&!p.phone})()"))
            ck('رجوع لصفحة الطلبات (طلباتي)', 'طلباتي' in await u.evaluate("document.body.innerText"))
            # service request
            await u.evaluate("go('svc')"); await W(u, 400)
            await u.click('.svk button:has-text("ماء")'); await u.fill('#sv_a', 'كركوك - عرفة'); await u.fill('#sv_n', 'تسريب'); await u.click('.svk button:has-text("كهرباء")'); await u.evaluate("$('la').value='35.47';$('lo').value='44.39'"); await W(u,200); await u.click('button:has-text("إرسال الطلب")'); await W(u, 1500)
            sv = await db(u, "(D.tables.svc||[]).map(r=>r.data)")
            ck('طلب الصيانة انحفظ', len(sv)==1 and sv[0]['ks']==['wt','el'] or sv[0]['ks']==['el','wt'] and sv[0]['st']=='new', sv)
            await u.evaluate("go('out')"); await W(u, 800)
            # landlord
            await login(u, OWN, '9999')
            await u.evaluate("go('apps')"); await W(u, 800)
            ck('المؤجر يشوف الطلب', 'ملاءمة' in await u.evaluate("document.body.innerText"))
            await u.click('button:has-text("قبول")'); await W(u, 1500)
            ap = await db(u, "(D.tables.apps||[]).map(r=>r.data)")
            ck('المؤجر صار مهتم', ap[0]['st']=='int', ap)
            ck('رقم المتقدم يظهر بعد الاهتمام', await u.query_selector('a[href="tel:%s"]' % U))
            await u.evaluate("go('out')"); await W(u, 800)
            await login(u, U, '1234'); await u.evaluate("go('apps')"); await W(u, 800)
            ck('المستأجر يشوف الحالة', 'تم قبول طلبك' in await u.evaluate("document.body.innerText"))
            await u.evaluate("go('notif')"); await W(u, 500)
            ck('إشعار ردّ المؤجر', 'ردّ المؤجر' in await u.evaluate("document.body.innerText"))
            # promo keep
            await u.evaluate("go('add')"); await W(u, 400)
            await u.fill('#ti', 'عنوان محفوظ'); await u.evaluate("if(document.getElementById('pt')&&!document.getElementById('pt').disabled)document.getElementById('pt').value='o'"); await u.fill('#pr', '123000')
            await u.evaluate("keepAdd();go('earn')"); await W(u, 300); await u.evaluate("go('add')"); await W(u, 400)
            ck('بيانات النشر تبقى بعد البرومو', await u.input_value('#ti')=='عنوان محفوظ' and await u.input_value('#pr')=='123000')
            # private option in publish form
            await u.evaluate("togPv()"); ck('خيار عائلة خاصة يفتح حقول', await u.evaluate("$('pvx').style.display")=='block')
            # maintenance
            await u.evaluate("S.cfg.maint=1;draw()"); await W(u, 300)
            ck('رسالة الصيانة تظهر', 'تحت الصيانة' in await u.evaluate("document.body.innerText") and not await u.query_selector('#nav button'))
            await u.evaluate("S.cfg.maint=0;draw()"); await W(u, 300)
            ck('رجوع التطبيق بعد الإيقاف', await u.query_selector('#nav button'))
            # sound toggle
            await u.evaluate("localStorage.ejari_snd='0'"); ck('الصوت يتوقف', not await u.evaluate("SND()"))
            await u.evaluate("localStorage.ejari_snd='1'"); ck('الصوت يشتغل', await u.evaluate("SND()"))
        except Exception: traceback.print_exc(); ck('features4 exception', False)
        # staff queue
        try:
            a = await page('cs/'); await a.evaluate("localStorage.setItem('ejari_ob','1')")
            await a.evaluate("go&&0"); await W(a, 300)
            await login(a, '07705020400', '0770') if False else None
        except Exception: pass
        ck('صفحة النقل القديمة محذوفة وزر الخدمات موجود', await u.evaluate("typeof techSheet==='function'&&!document.body.innerText.includes('النقل والتحميل')"))
        ck('عقار بكل سطر', await u.evaluate("(()=>{go('home');return getComputedStyle($('list')).gridTemplateColumns.trim().split(' ').length})()")==1)
        # hostile rows written straight to the DB must not execute or render
        try:
            await u.evaluate("""(()=>{const D=JSON.parse(localStorage.MOCKDB);window.__x=0;
              D.tables.profiles.find(r=>r.phone==='%s').data.photo='x)" onerror="window.__x=1" a="';
              D.tables.notifs=D.tables.notifs||[];D.tables.notifs.push({id:'h1',data:{k:'f',to:'%s',from:'%s',pid:'1" onmouseover="window.__x=2" x="',ts:Date.now()}});
              D.tables.dms=D.tables.dms||[];D.tables.dms.push({id:'h2',data:{k:"1';window.__x=3;'|%s",a:'%s',b:'%s',f:'%s',t:'hi',ts:Date.now()}});
              D.tables.props.push({id:'h3',data:{id:'1);window.__x=4;(',t:'house',st:'a',title:'x',ok:1,owner:'%s',price:1,photos:[],lat:35,lng:44}});
              localStorage.MOCKDB=JSON.stringify(D)})()""" % (OWN,U,OWN,U,OWN,U,OWN,OWN))
            await u.reload(); await W(u, 1500)
            if not await u.evaluate("!!(S.me&&!S.me.guest)"): await login(u, U, '1234')
            await u.evaluate("go('notif')"); await W(u, 600); await u.evaluate("go('inbox')"); await W(u, 600); await u.evaluate("go('home')"); await W(u, 600)
            print(await u.evaluate("JSON.stringify([window.__x,S.props.map(p=>p.id),Object.keys(S.dm),S.nt.map(n=>n.pid)])"))
            ck('صفوف خبيثة ما تنفذ ولا تنعرض', await u.evaluate("!window.__x&&!S.props.some(p=>String(p.id).includes('window'))&&!Object.keys(S.dm).some(k=>k.includes('window'))&&!S.nt.some(n=>String(n.pid).includes('window'))"))
            ck('رابط صورة خبيث ينشال', await u.evaluate("(S.users.find(x=>x.phone==='%s')||{}).photo===''" % OWN))
        except Exception: traceback.print_exc(); ck('hostile rows exception', False)
        try:
            await u.evaluate("S.cfg.minVer='9.0.0';draw()"); await W(u, 300)
            ck('نسخة قديمة تنحجب بشاشة تحديث', 'تحديث مطلوب' in await u.evaluate("document.body.innerText"))
            await u.evaluate("S.cfg.minVer=VER;draw()"); await W(u, 300)
            ck('النسخة الحالية ما تنحجب', 'تحديث مطلوب' not in await u.evaluate("document.body.innerText"))
        except Exception: traceback.print_exc(); ck('minVer exception', False)
        try:
            await u.evaluate("localStorage.removeItem('ejari_ob');OBS=1;OBI=0;draw()"); await W(u, 300)
            await u.evaluate("obDone()"); await W(u, 500)
            ck('الجولة التعريفية المتحركة تظهر (3 شرائح)', await u.evaluate("!!document.querySelector('.obp')&&document.querySelectorAll('.obd i').length===3&&OBN===0"))
            await u.evaluate("obNext()"); await W(u, 400)
            ck('التالي ينقل للشريحة الثانية', await u.evaluate("OBN===1&&document.querySelector('.obd i:nth-child(2)').classList.contains('on')"))
            await u.evaluate("obNext();obNext()"); await W(u, 500)
            ck('الجولة تنتهي وتفتح التطبيق', await u.evaluate("!document.querySelector('.obp')&&!!document.querySelector('#nav button')"))
            await u.evaluate("localStorage.ejari_bio='AAAA';BIOLOCK=1;draw()"); await W(u, 300)
            ck('قفل البصمة يظهر ويخفي التطبيق', 'فتح' in await u.evaluate("document.body.innerText") and not await u.query_selector('#nav button'))
            await u.evaluate("bioOff();draw()"); await W(u, 300)
            ck('بدون قفل يرجع التطبيق', await u.query_selector('#nav button') is not None)
        except Exception: traceback.print_exc(); ck('ui exception', False)
        try:
            # delta sync: after a full pull only changed rows come back, and untouched rows survive
            await u.evaluate("(()=>{const D=JSON.parse(localStorage.MOCKDB);D.tables.props.forEach(r=>r.updated_at='2020-01-01T00:00:00.000Z');localStorage.MOCKDB=JSON.stringify(D)})()")
            await u.evaluate("window.__fa=[];const o=fetchAll;fetchAll=async function(t,s){window.__fa.push([t,s||'']);return o(t,s)};pull('props',true)"); await W(u, 800)
            await u.evaluate("window.__fa=[]"); 
            await u.evaluate("(()=>{const D=JSON.parse(localStorage.MOCKDB);D.tables.props.push({id:'1800000000001',data:{id:1800000000001,t:'house',st:'a',title:'جديد دلتا',gov:'كركوك',city:'عرفة',price:1,size:1,phone:'07700000000',owner:'%s',desc:'-',lat:35,lng:44,photos:[],photo:'',ok:1,pd:0,rj:0,ts:Date.now()},updated_at:new Date(Date.now()+5000).toISOString()});localStorage.MOCKDB=JSON.stringify(D)})()" % OWN)
            n0 = await u.evaluate("S.props.length")
            await u.evaluate("pull('props')"); await W(u, 800)
            fa = await u.evaluate("window.__fa")
            ck('السحب التالي دلتا (مع علامة وقت)', fa and fa[0][0]=='props' and fa[0][1]!='', fa)
            ck('الصف الجديد انضاف والباقي بقى', await u.evaluate("S.props.length")==n0+1 and await u.evaluate("S.props.some(p=>p.id==1800000000001)"))
            await u.evaluate("dropRow('props','1800000000001')")
            ck('حذف لحظي بدون سحب', not await u.evaluate("S.props.some(p=>p.id==1800000000001)"))
        except Exception: traceback.print_exc(); ck('delta exception', False)
        ck('لا أخطاء JS', not ERR, ERR)
        await br.close()
    srv.terminate(); print(f'{sum(R)}/{len(R)}'); sys.exit(0 if all(R) else 1)
asyncio.run(main())
