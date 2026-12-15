"""Offline / weak connection: full-screen 'no internet' page only when there is nothing cached, retry button, weak-network bar."""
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
            await u.evaluate("S.props=[{id:1}]")
            await u.evaluate("window.dispatchEvent(new Event('offline'))");await u.wait_for_timeout(200)
            ck('بدون نت ومعاه بيانات محفوظة: شريط فقط بدون شاشة كاملة', await u.evaluate("!document.getElementById('nets')&&!!document.getElementById('offb')"))
            await u.evaluate("S.props=[]")
            await u.evaluate("window.dispatchEvent(new Event('offline'))");await u.wait_for_timeout(200)
            ck('بدون نت وبدون بيانات: تظهر شاشة لا يوجد اتصال', await u.evaluate("!!document.getElementById('nets')&&document.getElementById('nets').textContent.includes('لا يوجد اتصال بالإنترنت')&&!!document.getElementById('netr')"))
            await u.evaluate("window.dispatchEvent(new Event('offline'))");await u.wait_for_timeout(100)
            ck('ما تتكرر الشاشة', await u.evaluate("document.querySelectorAll('#nets').length===1"))
            await u.evaluate("window.dispatchEvent(new Event('online'))");await u.wait_for_timeout(300)
            ck('رجوع النت يخفي الشاشة', await u.evaluate("!document.getElementById('nets')"))
            await u.evaluate("netScr(1);window.__f=0;pull=async()=>{window.__f++;throw new Error('net')};0");await u.click('#netr');await u.wait_for_timeout(400)
            ck('زر تحديث بفشل: تبقى الشاشة والزر يرجع شغال', await u.evaluate("!!document.getElementById('nets')&&!document.getElementById('netr').disabled&&window.__f>0"))
            await u.evaluate("pull=async()=>{};0")
            await u.click('#netr');await u.wait_for_timeout(500)
            ck('زر تحديث بنجاح: تختفي الشاشة', await u.evaluate("!document.getElementById('nets')"))
            await u.evaluate("Object.defineProperty(navigator,'connection',{value:{effectiveType:'2g',rtt:2500,addEventListener(){}},configurable:true});OFFL=false;offBar()")
            ck('إنترنت ضعيف: شريط تنبيه', await u.evaluate("(document.getElementById('offb')||{}).textContent==='الإنترنت ضعيف، قد يتأخر التحميل'"), await u.evaluate("(document.getElementById('offb')||{}).textContent"))
            await u.evaluate("Object.defineProperty(navigator,'connection',{value:{effectiveType:'4g',rtt:80,addEventListener(){}},configurable:true});offBar()")
            ck('رجوع السرعة: يختفي الشريط', await u.evaluate("!document.getElementById('offb')"))
            await u.evaluate("S.props=[{id:1,t:'x'}];S.users=[];S.anns=[];S.chats=[];0")
            ck('مؤشر حجم البيانات بالإدارة: يعرض الأجزاء والمجموع', await u.evaluate("(()=>{const h=dataCard();return h.includes('حجم البيانات المحمّلة')&&h.includes('المجموع')&&h.includes('KB')&&h.includes('حجم مريح')})()"))
            await u.evaluate("S.props=Array.from({length:2100},(_,i)=>({id:i}));0")
            ck('مؤشر حجم البيانات: تحذير عند كثرة الإعلانات', await u.evaluate("dataCard().includes('الحجم كبير')"))
            await u.evaluate("S.props=[];0")
        except Exception:
            ck('سيناريو الأوفلاين', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
