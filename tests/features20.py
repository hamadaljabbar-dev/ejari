"""24-hour places map: pure helpers, data registration, customer and owner screens, admin review."""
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
        await ctx.route('**/vendor/supabase.js',rsb);await ctx.route('**/cdn.jsdelivr.net/**',rsb);await ctx.route('**/fonts.g*/**',lambda r:r.abort())
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        u=await ctx.new_page();u.on('pageerror',lambda e:ERR.append(str(e)[:200]))
        await u.goto(B);await u.wait_for_timeout(800)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await u.reload();await u.wait_for_timeout(1200)
        try:
            ev=lambda js:u.evaluate(js)
            # --- Task 3: data layer and pure helpers ---
            await ev("S.cfg={};S.me={phone:'07700000001',role:'user'};0")
            ck('m24On: مخفي افتراضياً', await ev("m24On()===false"))
            await ev("S.cfg.m24=1;0")
            ck('m24On: يظهر لما المفتاح شغال', await ev("m24On()===true"))
            await ev("S.cfg={};S.me={phone:'07700000002',role:'admin'};0")
            ck('m24On: الأدمن يشوفه دائماً', await ev("m24On()===true"))
            await ev("S.me={phone:'07700000001',role:'user'};0")
            ck('m24Dist: نفس النقطة صفر', await ev("m24Dist({la:35.46,lo:44.39},{la:35.46,lo:44.39})===0"))
            ck('m24Dist: كركوك-بغداد قريبة من 230 كم', await ev("(()=>{const d=m24Dist({la:35.4681,lo:44.3922},{la:33.3152,lo:44.3661});return d>225&&d<245})()"))
            ck('m24Dist: ناقص إحداثية يرجع null', await ev("m24Dist({la:35.4,lo:null},{la:35,lo:44})===null&&m24Dist(null,{la:1,lo:1})===null"))
            await ev("""window.PL=[{id:'a',ok:1,hd:0,ts:1,la:35.46,lo:44.40},
              {id:'b',ok:1,hd:0,ts:3,la:35.50,lo:44.50},
              {id:'c',ok:1,hd:1,ts:9,la:35.46,lo:44.39},
              {id:'d',ok:0,hd:0,ts:9,la:35.46,lo:44.39},
              {id:'e',ok:1,hd:0,ts:2,la:35.462,lo:44.392}];0""")
            ck('m24Rank: يستبعد المخفي وغير المعتمد', await ev("m24Rank(PL,null).map(p=>p.id).sort().join()==='a,b,e'"))
            ck('m24Rank: بدون موقع الأحدث أولاً', await ev("m24Rank(PL,null).map(p=>p.id).join()==='b,e,a'"))
            ck('m24Rank: مع الموقع الأقرب أولاً', await ev("m24Rank(PL,{la:35.46,lo:44.39}).map(p=>p.id).join()==='e,a,b'"))
            ck('m24Rank: يضيف المسافة d بالكم', await ev("(()=>{const r=m24Rank(PL,{la:35.46,lo:44.39});return typeof r[0].d==='number'&&r[0].d<r[2].d})()"))
            ck('m24Rank: لا يغيّر الأصل', await ev("PL.map(p=>p.id).join()==='a,b,c,d,e'&&PL[0].d===undefined"))
            ck('تصنيفات M24K: ثمانية (سوبرماركت، مطعم، مخبز منفصلين)', await ev("Object.keys(M24K).join()==='ph,sm,rs,bk,fu,cr,hl,ot'&&M24K.rs[0]==='مطعم'&&M24K.bk[0]==='مخبز'&&M24K.sm[0]==='سوبرماركت'"))
            ck('تسجيل الجدول: RO وAP وWR وبدون PUB/PRIV', await ev("typeof RO.m24_places==='function'&&typeof AP.m24_places==='function'&&WR.m24_places==='iud'&&!PUB.includes('m24_places')&&!PRIV.includes('m24_places')"))
            ck('AP/RO: يرجّعون نفس الصفوف', await ev("(()=>{AP.m24_places([{id:'m_1',data:{n:'ص'}}]);return JSON.stringify(RO.m24_places())==='[{\"id\":\"m_1\",\"data\":{\"n\":\"ص\",\"id\":\"m_1\"}}]'})()"))
            ck('تسجيل الخروج يفرّغ بيانات الخريطة', await ev("(()=>{clearSession();return S.m24.length===0})()"))
            # --- Task 4: customer screens ---
            await ev("""pull=async()=>0;window.__c=[];window.__ask=0;loc=null;
              S.me={phone:'07755555555',name:'زبون',role:'user'};S.cfg={m24:1};M24F='';M24S='';
              S.m24=[{id:'m_1',u:'07711111111',n:'صيدلية الشفاء',c:'ph',ph:'07701234567',la:35.46,lo:44.40,ok:1,hd:0,ts:3},
                     {id:'m_2',u:'07722222222',n:'مخبز النور',c:'rs',ph:'07709999999',la:35.50,lo:44.50,ok:1,hd:0,ts:2},
                     {id:'m_3',u:'07733333333',n:'محطة مخفية',c:'fu',ph:'07708888888',la:35.46,lo:44.39,ok:1,hd:1,ts:9},
                     {id:'m_4',u:'07744444444',n:'بانتظار الموافقة',c:'ph',ph:'07707777777',la:35.46,lo:44.39,ok:0,hd:0,ts:9}];
              sb={rpc:async(n,a)=>{__c.push([n,a]);await new Promise(r=>setTimeout(r,60));return window.__fail?{data:null,error:{message:window.__fail}}:{data:1,error:null}}};0""")
            ck('m24Entry: يظهر مع المفتاح ويختفي بدونه', await ev("(()=>{const a=m24Entry();S.cfg={};const b=m24Entry();S.cfg={m24:1};return a.includes('24 ساعة')&&a.includes(\"go('m24')\")&&b===''})()"))
            ck('منزلي: بلاطة 24 ساعة تفتح القسم', await ev("(()=>{tab='hm';draw();const a=document.getElementById('app').innerHTML.includes(\"hmGo('m24')\");hmGo('m24');return a&&tab==='m24'})()"))
            await ev("tab='m24';draw()")
            ck('الشاشة: خريطة وقائمة بالمعتمد غير المخفي فقط', await ev("(()=>{const t=document.getElementById('app').innerText;return !!document.querySelector('#app .lmap')&&t.includes('صيدلية الشفاء')&&t.includes('مخبز النور')&&!t.includes('محطة مخفية')&&!t.includes('بانتظار الموافقة')})()"))
            ck('الدبابيس: بعدد الأماكن الظاهرة', await ev("(()=>{const el=document.querySelector('#app .lmap');return MAPS[el.id].pins.length===2})()"))
            await ev("m24Fil('rs')")
            ck('فلتر التصنيف: يقلّل القائمة والدبابيس', await ev("(()=>{const t=document.getElementById('app').innerText;const el=document.querySelector('#app .lmap');return t.includes('مخبز النور')&&!t.includes('صيدلية الشفاء')&&MAPS[el.id].pins.length===1})()"))
            await ev("m24Fil('')")
            ck('بدون موقع: القائمة بدون مسافة وبدون خطأ', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('صيدلية الشفاء')&&!/كم/.test(document.querySelector('#app .m24l').innerText)&&t.includes('رتّب الأقرب')})()"))
            await ev("loc=[35.46,44.39];draw()")
            ck('مع الموقع: الأقرب أولاً مع المسافة بالكم', await ev("(()=>{const c=[...document.querySelectorAll('#app .m24c b')].map(x=>x.innerText);return c[0]==='صيدلية الشفاء'&&/كم/.test(document.querySelector('#app .m24l').innerText)})()"))
            ck('زر الاتصال: tel بالرقم الصحيح', await ev("!!document.querySelector('#app a[href=\"tel:07701234567\"]')"))
            ck('زر وصّلني: مسار من موقع المستخدم إلى المحل', await ev("!!document.querySelector('#app a[href*=\"google.com/maps/dir/?api=1&destination=35.46,44.4&origin=35.46,44.39\"]')&&document.getElementById('app').innerText.includes('وصّلني')"))
            ck('شاشة 24 ساعة: زر إضافة مكانك ظاهر', await ev("(()=>{const h=document.getElementById('app').innerHTML;return h.includes('m24Open()')&&document.getElementById('app').innerText.includes('+ أضف مكانك')})()"))
            await ev("loc=null;draw()")
            ck('بدون موقع: مسار بدون origin (خرائط Google تستخدم موقعه)', await ev("(()=>{const a=document.querySelector('#app a[href*=\"maps/dir\"]');return !!a&&!a.href.includes('origin=')})()"))
            await ev("loc=[35.46,44.39];draw()")
            await ev("S.me={guest:1,phone:'g1',name:'زائر'};window.ask=(m)=>{__ask++;return Promise.resolve(false)};m24Report('m_1')");await u.wait_for_timeout(200)
            ck('الزائر: بلاغ يفتح شاشة الدخول بدل الإرسال', await ev("__ask>=1&&!__c.some(c=>c[0]==='m24_report')"))
            await ev("S.me={phone:'07755555555',name:'زبون',role:'user'};__ask=0;window.ask=()=>Promise.resolve(false);m24Report('m_1')");await u.wait_for_timeout(200)
            ck('رفض التأكيد: ما يُرسل بلاغ', await ev("!__c.some(c=>c[0]==='m24_report')"))
            await ev("window.ask=()=>Promise.resolve(true);window.__sends=Promise.all([m24Report('m_1'),m24Report('m_1')]);0");await u.wait_for_timeout(400)
            ck('بلاغ مؤكد: استدعاء واحد بالمعاملات الصحيحة (ضغطة مزدوجة)', await ev("__c.filter(c=>c[0]==='m24_report').length===1&&JSON.stringify(__c.find(c=>c[0]==='m24_report')[1])===JSON.stringify({p_place:'m_1'})"))
            await ev("__c.length=0;window.__fail='own_place';m24Report('m_1')");await u.wait_for_timeout(300)
            ck('خطأ السيرفر: رسالة عربية', await ev("(document.querySelector('.tst')||{}).textContent.includes('مكانك')"))
            await ev("window.__fail=0;S.cfg={};S.me={phone:'07755555555',role:'user'};tab='m24';draw()")
            ck('القسم مخفي: رسالة غير متوفر', await ev("document.getElementById('app').innerText.includes('القسم غير متوفر')"))
            # --- Task 5: owner screens ---
            await ev("""window.__saves=0;schedPush=()=>{window.__saves++};window.ask=()=>Promise.resolve(true);window.__c.length=0;
              S.me={phone:'07711111111',name:'صاحب',role:'user'};S.cfg={m24:1};S.m24=[
                {id:'m_1',u:'07711111111',n:'صيدلية الشفاء',c:'ph',ph:'07701234567',la:35.46,lo:44.40,ok:1,pd:0,hd:0,rc:0,rj:0,rr:'',ts:3},
                {id:'m_h',u:'07711111111',n:'محطة الأمل',c:'fu',ph:'07708888888',la:35.47,lo:44.41,ok:1,pd:0,hd:1,rc:3,rj:0,rr:'',ts:2},
                {id:'m_r',u:'07711111111',n:'مطعم مرفوض',c:'rs',ph:'07707777777',la:35.47,lo:44.41,ok:0,pd:0,hd:0,rc:0,rj:1,rr:'الموقع غير دقيق',ts:1},
                {id:'m_o',u:'07722222222',n:'مكان شخص ثاني',c:'ph',ph:'07706666666',la:35.5,lo:44.5,ok:1,pd:0,hd:0,rc:0,rj:0,rr:'',ts:5}];0""")
            ck('الإعدادات: صف أماكني يظهر مع المفتاح', await ev("(()=>{tab='set';draw();return document.getElementById('app').innerText.includes('أماكني (24 ساعة)')})()"))
            await ev("tab='m24r';draw()")
            ck('أماكني: يعرض أماكنه فقط مع الحالات', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('صيدلية الشفاء')&&t.includes('معتمد')&&t.includes('مخفي مؤقتاً')&&t.includes('الموقع غير دقيق')&&!t.includes('مكان شخص ثاني')})()"))
            await ev("m24Edit('');")
            ck('نموذج جديد: id بنمط m_ والحقول موجودة', await ev("/^m_[a-z0-9]{6,}$/.test(M24R.id)&&!!document.getElementById('m24n')&&!!document.getElementById('m24p')&&!!document.getElementById('m24c')"))
            await ev("document.getElementById('m24n').value='';m24Save()")
            ck('بدون اسم: يرفض', await ev("S.m24.length===4&&(document.querySelector('.tst')||{}).textContent.includes('اسم')"))
            await ev("document.getElementById('m24n').value='صيدلية الأمل';document.getElementById('m24p').value='123';m24Save()")
            ck('هاتف غير صحيح: يرفض', await ev("S.m24.length===4&&(document.querySelector('.tst')||{}).textContent.includes('رقم')"))
            await ev("document.getElementById('m24p').value='07705556677';m24Save()")
            ck('بدون موقع: يرفض', await ev("S.m24.length===4&&(document.querySelector('.tst')||{}).textContent.includes('موقع')"))
            await ev("document.getElementById('m24c').value='ph';document.getElementById('la').value='35.46';document.getElementById('lo').value='44.39';window.__sv=Promise.all([m24Save(),m24Save()]);0");await u.wait_for_timeout(300)
            ck('إرسال صحيح: مكان واحد معلّق بدون اعتماد (ضغطة مزدوجة)', await ev("(()=>{const n=S.m24.filter(p=>p.n==='صيدلية الأمل');return n.length===1&&n[0].ok===0&&n[0].pd===1&&n[0].hd===0&&n[0].u==='07711111111'&&/^m_/.test(n[0].id)&&n[0].la===35.46&&__saves>=1})()"))
            ck('بعد الإرسال: يرجع لأماكني ويظهر بانتظار الموافقة', await ev("tab==='m24r'&&document.getElementById('app').innerText.includes('بانتظار الموافقة')"))
            await ev("m24Edit('m_1');document.getElementById('m24n').value='صيدلية الشفاء الجديدة';m24Save()")
            ck('تعديل الاسم: يرجع المكان للمراجعة محلياً', await ev("(()=>{const p=S.m24.find(x=>x.id==='m_1');return p.n==='صيدلية الشفاء الجديدة'&&p.ok===0&&p.pd===1&&S.m24.filter(x=>x.id==='m_1').length===1})()"))
            await ev("S.m24.push(...[1,2,3].map(i=>({id:'m_x'+i,u:'07711111111',n:'x'+i,c:'ot',ph:'07700000000',la:35,lo:44,ok:0,pd:1,hd:0,rc:0,rj:0,rr:'',ts:i})));0")
            await ev("m24Edit('');")
            ck('الحد 5 أماكن: يمنع إضافة السادس', await ev("(()=>{const n=S.m24.filter(p=>p.u==='07711111111').length;return n>=5&&tab!=='m24e'&&(document.querySelector('.tst')||{}).textContent.includes('5')})()"))
            await ev("m24Del('m_x1')");await u.wait_for_timeout(200)
            ck('حذف: يزيل المكان ويحفظ', await ev("!S.m24.some(x=>x.id==='m_x1')&&__saves>=2"))
            await ev("S.me={guest:1,phone:'g1',name:'زائر'};window.__ask=0;window.ask=(m)=>{__ask++;return Promise.resolve(false)};tab='home';m24Open()");await u.wait_for_timeout(200)
            ck('الزائر: فتح أماكني يعرض شاشة الدخول', await ev("__ask>=1&&tab!=='m24r'"))
            # --- Task 6: admin review and switch ---
            await ev("""window.__c.length=0;window.__saves=0;window.__fail=0;pull=async()=>0;
              S.me={phone:'07700000002',name:'مدير',role:'admin'};S.cfg={};SVV='m';
              S.m24=[{id:'m_p',u:'07711111111',n:'جديد كامل',c:'ph',ph:'07701234567',la:35.46,lo:44.40,ok:0,pd:1,hd:0,rc:0,rj:0,rr:'',ts:5},
                     {id:'m_np',u:'07711111112',n:'جديد بلا هاتف',c:'ph',ph:'',la:35.46,lo:44.40,ok:0,pd:1,hd:0,rc:0,rj:0,rr:'',ts:4},
                     {id:'m_rj',u:'07711111113',n:'للرفض',c:'rs',ph:'07701112233',la:35.46,lo:44.40,ok:0,pd:1,hd:0,rc:0,rj:0,rr:'',ts:3},
                     {id:'m_h',u:'07711111114',n:'مخفي ببلاغات',c:'fu',ph:'07708888888',la:35.47,lo:44.41,ok:1,pd:0,hd:1,rc:3,rj:0,rr:'',ts:2},
                     {id:'m_ok',u:'07711111115',n:'معتمد عادي',c:'cr',ph:'07709990000',la:35.47,lo:44.41,ok:1,pd:0,hd:0,rc:0,rj:0,rr:'',ts:1}];
              sb={rpc:async(n,a)=>{__c.push([n,a]);return window.__fail?{data:null,error:{message:window.__fail}}:{data:null,error:null}}};0""")
            ck('شريط الخدمات: قسم 24 ساعة مع عدّاد المعلّق والمخفي', await ev("(()=>{const h=svSeg();return h.includes('24 ساعة')&&h.includes('(4)')})()"))
            ck('اللوحة: الأدمن يرى زر التشغيل وكل الأقسام', await ev("(()=>{const h=m24Adm();return h.includes('تشغيل قسم 24 ساعة')&&h.includes('جديد كامل')&&h.includes('مخفي ببلاغات')&&h.includes('3 بلاغات')})()"))
            await ev("m24AdmSet('m_p','ok')")
            ck('اعتماد: ok=1, pd=0 ويحفظ', await ev("(()=>{const p=S.m24[0];return p.ok===1&&p.pd===0&&p.rj===0&&__saves>=1})()"))
            await ev("m24AdmSet('m_np','ok')")
            ck('اعتماد بلا هاتف: مرفوض برسالة', await ev("S.m24[1].ok===0&&(document.querySelector('.tst')||{}).textContent.includes('هاتف')"))
            await ev("window.prompt=()=>'';m24AdmSet('m_rj','rj')")
            ck('رفض بلا سبب: ما يتغيّر شي', await ev("S.m24[2].rj===0&&S.m24[2].pd===1"))
            await ev("window.prompt=()=>'الموقع غير دقيق';m24AdmSet('m_rj','rj')")
            ck('رفض: rj=1 مع السبب', await ev("(()=>{const p=S.m24[2];return p.rj===1&&p.ok===0&&p.pd===0&&p.rr==='الموقع غير دقيق'})()"))
            await ev("window.ask=()=>Promise.resolve(true);m24AdmRev('m_h','keep')");await u.wait_for_timeout(250)
            ck('إبقاء المخفي: يستدعي m24_review ويرجع الظهور', await ev("(()=>{const c=__c.find(x=>x[0]==='m24_review');return !!c&&JSON.stringify(c[1])===JSON.stringify({p_place:'m_h',p_act:'keep'})&&S.m24[3].hd===0&&S.m24[3].rc===0})()"))
            await ev("__c.length=0;S.m24[3].hd=1;S.m24[3].rc=3;m24AdmRev('m_h','remove')");await u.wait_for_timeout(250)
            ck('إزالة المخفي: يستدعي m24_review ويلغي الاعتماد', await ev("(()=>{const c=__c.find(x=>x[0]==='m24_review');return !!c&&c[1].p_act==='remove'&&S.m24[3].ok===0&&S.m24[3].rj===1})()"))
            await ev("__c.length=0;window.__fail='forbidden';S.m24[3].ok=1;S.m24[3].hd=1;m24AdmRev('m_h','keep')");await u.wait_for_timeout(250)
            ck('فشل السيرفر: لا يغيّر الحالة المحلية', await ev("S.m24[3].hd===1&&S.m24[3].ok===1"))
            await ev("window.__fail=0;S.cfg={};m24Flag()")
            ck('مفتاح القسم: يقلب cfg.m24 ويحفظ', await ev("S.cfg.m24===1&&m24On()&&__saves>=1"))
            await ev("m24Flag()")
            ck('مفتاح القسم: يرجع يطفيه', await ev("!S.cfg.m24"))
            await ev("S.me.role='cs';m24Flag()")
            ck('غير الأدمن (cs) ما يقدر يقلب المفتاح', await ev("!S.cfg.m24&&!m24Adm().includes('تشغيل قسم 24 ساعة')"))
        except Exception:
            ck('سيناريو خريطة 24', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
