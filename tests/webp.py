"""Image encoding: WebP for listing photos with a JPEG fallback."""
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
            await ev("""window.mkFile=async()=>{const c=document.createElement('canvas');c.width=400;c.height=300;const x=c.getContext('2d');x.fillStyle='#c33';x.fillRect(0,0,400,300);x.fillStyle='#fff';x.fillRect(50,50,100,100);const b=await new Promise(r=>c.toBlob(r,'image/png'));return new File([b],'a.png',{type:'image/png'})};0""")
            ck('canvasUrl بدون علم: JPEG (نفس السلوك السابق)', await ev("(async()=>{const u=await canvasUrl(await mkFile(),1280,1280,0,.8);return u.startsWith('data:image/jpeg;base64,')})()"))
            ck('canvasUrl مع علم webp: WebP', await ev("(async()=>{const u=await canvasUrl(await mkFile(),1280,1280,0,.8,1);return u.startsWith('data:image/webp;base64,')})()"))
            ck('WebP أصغر من JPEG لنفس الصورة', await ev("(async()=>{const f=await mkFile();const a=await canvasUrl(f,1280,1280,0,.8),b=await canvasUrl(f,1280,1280,0,.8,1);return b.length<a.length})()"))
            ck('المتصفح بلا دعم WebP: رجوع تلقائي إلى JPEG', await ev("(async()=>{const o=HTMLCanvasElement.prototype.toDataURL;HTMLCanvasElement.prototype.toDataURL=function(t,q){return t==='image/webp'?o.call(this,'image/png'):o.call(this,t,q)};try{const u=await canvasUrl(await mkFile(),1280,1280,0,.8,1);return u.startsWith('data:image/jpeg;base64,')}finally{HTMLCanvasElement.prototype.toDataURL=o}})()"))
            ck('بطاقة الوظيفة تبقى JPEG (الخادم يطلبها)', await ev("(async()=>{const u=await canvasUrl(await mkFile(),1200,675,1,.84);return u.startsWith('data:image/jpeg;base64,')})()"))
            ck('media(): امتداد webp من نوع الملف', await ev("(async()=>{let p='';stUp=async(b,pa)=>{p=pa};stPub=x=>x;const u=await canvasUrl(await mkFile(),640,640,0,.8,1);await media(u,'t');return /\\.webp$/.test(p)})()"))
        except Exception:
            ck('سيناريو الصور', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
