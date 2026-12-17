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
            ck('تصنيفات M24K: ستة', await ev("Object.keys(M24K).join()==='ph,fd,fu,cr,hl,ot'"))
            ck('تسجيل الجدول: RO وAP وWR وبدون PUB/PRIV', await ev("typeof RO.m24_places==='function'&&typeof AP.m24_places==='function'&&WR.m24_places==='iud'&&!PUB.includes('m24_places')&&!PRIV.includes('m24_places')"))
            ck('AP/RO: يرجّعون نفس الصفوف', await ev("(()=>{AP.m24_places([{id:'m_1',data:{n:'ص'}}]);return JSON.stringify(RO.m24_places())==='[{\"id\":\"m_1\",\"data\":{\"n\":\"ص\",\"id\":\"m_1\"}}]'})()"))
            ck('تسجيل الخروج يفرّغ بيانات الخريطة', await ev("(()=>{clearSession();return S.m24.length===0})()"))
            # --- Task 4: customer screens ---
            await ev("""pull=async()=>0;window.__c=[];window.__ask=0;loc=null;
              S.me={phone:'07755555555',name:'زبون',role:'user'};S.cfg={m24:1};M24F='';M24S='';
              S.m24=[{id:'m_1',u:'07711111111',n:'صيدلية الشفاء',c:'ph',ph:'07701234567',la:35.46,lo:44.40,ok:1,hd:0,ts:3},
                     {id:'m_2',u:'07722222222',n:'مخبز النور',c:'fd',ph:'07709999999',la:35.50,lo:44.50,ok:1,hd:0,ts:2},
                     {id:'m_3',u:'07733333333',n:'محطة مخفية',c:'fu',ph:'07708888888',la:35.46,lo:44.39,ok:1,hd:1,ts:9},
                     {id:'m_4',u:'07744444444',n:'بانتظار الموافقة',c:'ph',ph:'07707777777',la:35.46,lo:44.39,ok:0,hd:0,ts:9}];
              sb={rpc:async(n,a)=>{__c.push([n,a]);await new Promise(r=>setTimeout(r,60));return window.__fail?{data:null,error:{message:window.__fail}}:{data:1,error:null}}};0""")
            ck('m24Entry: يظهر مع المفتاح ويختفي بدونه', await ev("(()=>{const a=m24Entry();S.cfg={};const b=m24Entry();S.cfg={m24:1};return a.includes('24 ساعة')&&a.includes(\"go('m24')\")&&b===''})()"))
            ck('الرئيسية: بطاقة 24 ساعة تظهر', await ev("(()=>{tab='home';detail=null;draw();return !!document.querySelector('#app [onclick*=\"go(\\'m24\\')\"]')})()"))
            await ev("tab='m24';draw()")
            ck('الشاشة: خريطة وقائمة بالمعتمد غير المخفي فقط', await ev("(()=>{const t=document.getElementById('app').innerText;return !!document.querySelector('#app .lmap')&&t.includes('صيدلية الشفاء')&&t.includes('مخبز النور')&&!t.includes('محطة مخفية')&&!t.includes('بانتظار الموافقة')})()"))
            ck('الدبابيس: بعدد الأماكن الظاهرة', await ev("(()=>{const el=document.querySelector('#app .lmap');return MAPS[el.id].pins.length===2})()"))
            await ev("m24Fil('fd')")
            ck('فلتر التصنيف: يقلّل القائمة والدبابيس', await ev("(()=>{const t=document.getElementById('app').innerText;const el=document.querySelector('#app .lmap');return t.includes('مخبز النور')&&!t.includes('صيدلية الشفاء')&&MAPS[el.id].pins.length===1})()"))
            await ev("m24Fil('')")
            ck('بدون موقع: القائمة بدون مسافة وبدون خطأ', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('صيدلية الشفاء')&&!/كم/.test(document.querySelector('#app .m24l').innerText)&&t.includes('رتّب الأقرب')})()"))
            await ev("loc=[35.46,44.39];draw()")
            ck('مع الموقع: الأقرب أولاً مع المسافة بالكم', await ev("(()=>{const c=[...document.querySelectorAll('#app .m24c b')].map(x=>x.innerText);return c[0]==='صيدلية الشفاء'&&/كم/.test(document.querySelector('#app .m24l').innerText)})()"))
            ck('زر الاتصال: tel بالرقم الصحيح', await ev("!!document.querySelector('#app a[href=\"tel:07701234567\"]')"))
            ck('زر الخرائط: رابط بالإحداثيات', await ev("!!document.querySelector('#app a[href*=\"google.com/maps?q=35.46,44.4\"]')"))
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
        except Exception:
            ck('سيناريو خريطة 24', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
