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
            await ev("""window.L=[{id:'a',ok:1,hd:0,ts:1,la:35.46,lo:44.40},
              {id:'b',ok:1,hd:0,ts:3,la:35.50,lo:44.50},
              {id:'c',ok:1,hd:1,ts:9,la:35.46,lo:44.39},
              {id:'d',ok:0,hd:0,ts:9,la:35.46,lo:44.39},
              {id:'e',ok:1,hd:0,ts:2,la:35.462,lo:44.392}];0""")
            ck('m24Rank: يستبعد المخفي وغير المعتمد', await ev("m24Rank(L,null).map(p=>p.id).sort().join()==='a,b,e'"))
            ck('m24Rank: بدون موقع الأحدث أولاً', await ev("m24Rank(L,null).map(p=>p.id).join()==='b,e,a'"))
            ck('m24Rank: مع الموقع الأقرب أولاً', await ev("m24Rank(L,{la:35.46,lo:44.39}).map(p=>p.id).join()==='e,a,b'"))
            ck('m24Rank: يضيف المسافة d بالكم', await ev("(()=>{const r=m24Rank(L,{la:35.46,lo:44.39});return typeof r[0].d==='number'&&r[0].d<r[2].d})()"))
            ck('m24Rank: لا يغيّر الأصل', await ev("L.map(p=>p.id).join()==='a,b,c,d,e'&&L[0].d===undefined"))
            ck('تصنيفات M24K: ستة', await ev("Object.keys(M24K).join()==='ph,fd,fu,cr,hl,ot'"))
            ck('تسجيل الجدول: RO وAP وWR وبدون PUB/PRIV', await ev("typeof RO.m24_places==='function'&&typeof AP.m24_places==='function'&&WR.m24_places==='iud'&&!PUB.includes('m24_places')&&!PRIV.includes('m24_places')"))
            ck('AP/RO: يرجّعون نفس الصفوف', await ev("(()=>{AP.m24_places([{id:'m_1',data:{n:'ص'}}]);return JSON.stringify(RO.m24_places())==='[{\"id\":\"m_1\",\"data\":{\"n\":\"ص\",\"id\":\"m_1\"}}]'})()"))
            ck('تسجيل الخروج يفرّغ بيانات الخريطة', await ev("(()=>{clearSession();return S.m24.length===0})()"))
        except Exception:
            ck('سيناريو خريطة 24', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
