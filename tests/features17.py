"""R2 file storage on the client: off -> Supabase Storage only; on -> /api/up, /api/dl, /api/rm with automatic fallback to Supabase."""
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
        mode={'up':200,'dl':200};reqs=[]
        async def up(r):
            reqs.append(('up',r.request.url,r.request.headers.get('authorization')))
            await r.fulfill(status=mode['up'],content_type='application/json',body='{"ok":true}')
        async def dl(r):
            reqs.append(('dl',r.request.url,r.request.headers.get('authorization')))
            await r.fulfill(status=mode['dl'],content_type='image/jpeg',body=b'\xff\xd8\xff')
        async def rm(r):
            reqs.append(('rm',r.request.url,r.request.post_data)); await r.fulfill(status=200,content_type='application/json',body='{"ok":true}')
        await ctx.route('**/api/up**',up);await ctx.route('**/api/dl**',dl);await ctx.route('**/api/rm**',rm)
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        u=await ctx.new_page();u.on('pageerror',lambda e:ERR.append(str(e)[:200]))
        await u.goto(B);await u.wait_for_timeout(800)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await u.reload();await u.wait_for_timeout(1200)
        await u.evaluate("""(()=>{window.__s=[];sb.auth.getSession=async()=>({data:{session:{access_token:'tok123'}}});
          sb.storage={from:b=>({upload:async(p)=>{window.__s.push('up:'+b+'/'+p);return{error:null}},createSignedUrls:async(ps)=>{window.__s.push('sign:'+b);return{data:ps.map(p=>({path:p,signedUrl:'sb:'+p})),error:null}},remove:async()=>{window.__s.push('rm:'+b);return{}},getPublicUrl:p=>({data:{publicUrl:'https://x.supabase.co/storage/v1/object/public/media/'+p}})})}})()""")
        try:
            blob="new Blob([new Uint8Array([1,2,3])],{type:'image/jpeg'})"
            await u.evaluate("S.cfg.r2=0")
            await u.evaluate(f"(async()=>{{await stUp('kyc','u/1.jpg',{blob},'image/jpeg')}})()");await u.wait_for_timeout(300)
            ck('مطفي: الرفع يروح لـ Supabase فقط', not reqs and await u.evaluate("__s.includes('up:kyc/u/1.jpg')"), reqs)
            ck('مطفي: الرابط العام من Supabase', 'supabase.co' in await u.evaluate("stPub('u/a.jpg')"))
            await u.evaluate("S.cfg.r2=1;__s.length=0")
            await u.evaluate(f"(async()=>{{await stUp('media','u/a.jpg',{blob},'image/jpeg')}})()");await u.wait_for_timeout(300)
            ck('مفعّل: الرفع عبر /api/up مع التوكن', reqs and reqs[0][0]=='up' and 'b=media' in reqs[0][1] and reqs[0][2]=='Bearer tok123' and not await u.evaluate("__s.length"), reqs)
            ck('مفعّل: الرابط العام من media.ejari.site', await u.evaluate("stPub('u/a.jpg')")=='https://media.ejari.site/u/a.jpg')
            ck('مفعّل: ملف ما انرفع لـ R2 يبقى رابطه من Supabase', 'supabase.co' in await u.evaluate("stPub('u/other.jpg')"))
            reqs.clear()
            r=await u.evaluate("(async()=>{const r=await stSign('cvs',['u/c.pdf'],300);return r.data[0].signedUrl})()")
            ck('مفعّل: الرابط الخاص من /api/dl (blob)', r.startswith('blob:') and reqs and reqs[0][0]=='dl', [r,reqs])
            mode['dl']=404;reqs.clear()
            r=await u.evaluate("(async()=>{const r=await stSign('cvs',['u/old.pdf'],300);return r.data[0].signedUrl})()")
            ck('ملف قديم غير موجود بـ R2: يرجع لرابط Supabase', r=='sb:u/old.pdf', r)
            mode['up']=404;reqs.clear();await u.evaluate("__s.length=0")
            await u.evaluate(f"(async()=>{{await stUp('kyc','u/2.jpg',{blob},'image/jpeg')}})()");await u.wait_for_timeout(300)
            ck('/api/up غير منشور (404): يرجع للرفع عبر Supabase', await u.evaluate("__s.includes('up:kyc/u/2.jpg')"))
            mode['up']=415
            err=await u.evaluate(f"(async()=>{{try{{await stUp('kyc','u/3.jpg',{blob},'image/jpeg');return 0}}catch(e){{return 1}}}})()")
            ck('رفض صريح من السيرفر (415): خطأ يظهر للمستخدم', err==1)
            reqs.clear();await u.evaluate("(()=>{stRm('cvs',['u/c.pdf'])})()");await u.wait_for_timeout(300)
            ck('الحذف يرسل لـ R2 ولـ Supabase', any(x[0]=='rm' for x in reqs) and await u.evaluate("__s.includes('rm:cvs')"), reqs)
        except Exception:
            ck('سيناريو R2', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
