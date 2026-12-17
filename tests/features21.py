"""Commute lines board: pure helpers, data registration, board, publish and request screens, admin review."""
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
            # --- Task 3: pure helpers and registration ---
            await ev("S.cfg={};S.me={phone:'07700000001',role:'user'};0")
            ck('lnOn: مخفي افتراضياً', await ev("lnOn()===false"))
            await ev("S.cfg.lines=1;0")
            ck('lnOn: يظهر لما المفتاح شغال', await ev("lnOn()===true"))
            await ev("S.cfg={};S.me={phone:'07700000002',role:'admin'};0")
            ck('lnOn: الأدمن يشوفه دائماً', await ev("lnOn()===true"))
            ck('lnLive: معتمد وغير منتهٍ فقط', await ev("lnLive({ok:1,ex:Date.now()+1e6})&&!lnLive({ok:0,ex:Date.now()+1e6})&&!lnLive({ok:1,ex:Date.now()-1})&&!lnLive({ok:1})"))
            ck('lnDays: أحد-خميس', await ev("lnDays([0,1,2,3,4])==='الأحد - الخميس'"))
            ck('lnDays: السبت-الخميس', await ev("lnDays([6,0,1,2,3,4])==='السبت - الخميس'"))
            ck('lnDays: أيام متفرقة', await ev("lnDays([2,0])==='الأحد، الثلاثاء'"))
            ck('lnDays: كل يوم', await ev("lnDays([0,1,2,3,4,5,6])==='كل يوم'"))
            await ev("""window.PL=[{id:'a',k:'d',ok:1,ex:Date.now()+1e6,fa:'الرشاد',to:'نفط الشمال',ts:1},
              {id:'b',k:'s',ok:1,ex:Date.now()+1e6,fa:'القلعة',to:'التربية',ts:3},
              {id:'c',k:'d',ok:1,ex:Date.now()-1,fa:'الرشاد',to:'نفط الشمال',ts:9},
              {id:'d',k:'d',ok:0,ex:Date.now()+1e6,fa:'الرشاد',to:'نفط الشمال',ts:9},
              {id:'e',k:'d',ok:1,ex:Date.now()+1e6,fa:'عرفة',to:'الرشاد',ts:2}];0""")
            ck('lnRank: يستبعد المنتهي وغير المعتمد', await ev("lnRank(PL,{}).map(p=>p.id).join()==='b,e,a'"))
            ck('lnRank: فلتر النوع', await ev("lnRank(PL,{k:'d'}).map(p=>p.id).join()==='e,a'"))
            ck('lnRank: فلتر المنطقة (من أو لوين)', await ev("lnRank(PL,{k:'d',area:'الرشاد'}).map(p=>p.id).join()==='e,a'&&lnRank(PL,{area:'القلعة'}).map(p=>p.id).join()==='b'"))
            ck('lnRank: لا يغيّر الأصل', await ev("PL.map(p=>p.id).join()==='a,b,c,d,e'"))
            ck('تسجيل الجدول: RO وAP بدون WR وبدون PUB/PRIV', await ev("typeof RO.ln_posts==='function'&&typeof AP.ln_posts==='function'&&WR.ln_posts===undefined&&!PUB.includes('ln_posts')&&!PRIV.includes('ln_posts')"))
            ck('AP/RO: يرجّعون نفس الصفوف', await ev("(()=>{AP.ln_posts([{id:'l_1',data:{fa:'ص'}}]);const r=RO.ln_posts();return r.length===1&&r[0].id==='l_1'&&r[0].data.fa==='ص'&&S.ln[0].id==='l_1'})()"))
            ck('تسجيل الخروج يفرّغ بيانات الخطوط', await ev("(()=>{S.lnm=[1];S.lnr=[1];S.lna=[1];clearSession();return S.ln.length===0&&S.lnm.length===0&&S.lnr.length===0&&S.lna.length===0})()"))
        except Exception:
            ck('سيناريو الخطوط', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
