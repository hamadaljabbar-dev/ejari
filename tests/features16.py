"""Edge-cached public reads: guests use /api/pub, fall back when it fails, logged-in users never use it, delta watermarks don't cross modes."""
import os, subprocess, sys, time, traceback, asyncio, json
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
        mode={'ok':True};reqs=[]
        row={'id':'901','data':{'id':'901','t':'house','pp':'rent','gov':'كركوك','city':'حزيران','price':111000,'size':120,'ok':1,'pd':0,'st':'a','owner':'07711111111','phone':'07711111111','ti':'عقار الكاش'},'updated_at':'2026-12-13T00:00:00+00:00'}
        async def pub(r):
            reqs.append(r.request.url)
            if not mode['ok']: await r.fulfill(status=404,body='nope');return
            t=r.request.url.split('t=')[1].split('&')[0]
            await r.fulfill(status=200,content_type='application/json',body=json.dumps([row] if t=='props' else []))
        await ctx.route('**/api/pub**',pub)
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        u=await ctx.new_page();u.on('pageerror',lambda e:ERR.append(str(e)[:200]))
        await u.goto(B);await u.wait_for_timeout(800)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await u.reload();await u.wait_for_timeout(1200)
        try:
            reqs.clear()
            await u.evaluate("(async()=>{S.me=null;PUBX=1;DW={};await pull('props',true)})()");await u.wait_for_timeout(500)
            ck('زائر: القراءة تمر عبر /api/pub', any('t=props' in x for x in reqs), reqs)
            ck('زائر: الإعلان الجاي من الكاش يظهر', await u.evaluate("S.props.some(p=>p.id===901)"))
            ck('زائر: علامة الوضع g=0 للتحديث التفاضلي', await u.evaluate("DW.props&&DW.props.uid===null"), await u.evaluate("JSON.stringify(DW.props||null)"))
            reqs.clear()
            await u.evaluate("(async()=>{await pull('props')})()");await u.wait_for_timeout(500)
            ck('زائر: التحديث التفاضلي يرسل since من العلامة', any('since=' in x for x in reqs), reqs)
            reqs.clear()
            await u.evaluate("(async()=>{S.me={phone:'07712345678',name:'علي',role:'user'};ME_ID='uid-t1';PUBX=1;await pull('props')})()");await u.wait_for_timeout(500)
            ck('مسجّل: ما يمر عبر /api/pub أبداً', not reqs, reqs)
            ck('مسجّل: تغيّر الوضع يعمل سحب كامل ويصير g=1', await u.evaluate("DW.props&&DW.props.uid==='uid-t1'"), await u.evaluate("JSON.stringify(DW.props||null)"))
            mode['ok']=False;reqs.clear()
            await u.evaluate("(()=>{window.__d=0;const f=sb.from.bind(sb);sb.from=(t)=>{if(t==='props_public')window.__d++;return f(t)}})()")
            await u.evaluate("(async()=>{S.me=null;ME_ID=null;PUBX=1;DW={};window.__e=0;try{await pull('props',true)}catch(e){window.__e=1}})()");await u.wait_for_timeout(600)
            ck('فشل /api/pub: يرجع للاستعلام المباشر بدون خطأ', await u.evaluate("window.__e===0&&PUBX===0&&window.__d>0"), await u.evaluate("[window.__e,PUBX,window.__d]"))
            n=len(reqs);await u.evaluate("(async()=>{await pull('props',true)})()");await u.wait_for_timeout(400)
            ck('بعد الفشل ما يعيد المحاولة بنفس الجلسة', len(reqs)==n, reqs)
        except Exception:
            ck('سيناريو الكاش', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
