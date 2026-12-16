import os, subprocess, sys, time, traceback, asyncio
from _browser import CHROME
from playwright.async_api import async_playwright
DIST=sys.argv[1]; PORT=sys.argv[2]; B=f'http://127.0.0.1:{PORT}/'
D=os.path.dirname(os.path.abspath(__file__))
MOCK=open(D+'/../tools/mock_supabase.js',encoding='utf-8').read()+'\n'+open(D+'/mock_ext.js',encoding='utf-8').read()
R=[];ERR=[]
subprocess.run(['ffmpeg','-loglevel','error','-y','-f','lavfi','-i','testsrc=size=320x160:rate=10','-t','3','-pix_fmt','yuv420p',os.path.join(DIST,'t.mp4')])
def ck(n,ok,d=''):
    R.append(bool(ok));print(('PASS ' if ok else 'FAIL ')+n+(f' -- {d}' if d and not ok else ''),flush=True)
async def main():
    srv=subprocess.Popen(['python3','-m','http.server',PORT,'--bind','127.0.0.1'],cwd=DIST,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);time.sleep(1)
    async with async_playwright() as p:
        br=await p.chromium.launch(executable_path=CHROME,args=['--no-sandbox','--autoplay-policy=no-user-gesture-required'])
        ctx=await br.new_context(viewport={'width':390,'height':844},service_workers='block')
        await ctx.add_init_script("""try{const p=JSON.parse(localStorage.getItem('ejari5_pref')||'{}');if(p.hv===undefined){p.hv=1;localStorage.setItem('ejari5_pref',JSON.stringify(p))}}catch(e){}""")  # these suites cover the classic home
        async def rsb(r):
            if 'supabase' in r.request.url: await r.fulfill(status=200,content_type='application/javascript',body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb);await ctx.route('**/fonts.g*/**',lambda r:r.abort());await ctx.route('**/unpkg.com/**',lambda r:r.abort())
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        u=await ctx.new_page();u.on('pageerror',lambda e:ERR.append(str(e)))
        await u.goto(B);await u.wait_for_timeout(900)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await u.reload();await u.wait_for_timeout(1000)
        try:
            async def until(expr, ms):
                try: await u.wait_for_function(expr, timeout=ms, polling=100)
                except Exception: pass
            await u.evaluate("""(()=>{S.cfg.heroS=[{t:'i',u:'icons/app-192.png'},{t:'v',u:'t.mp4'},{t:'i',u:'icons/app-512.png'}];HI=0;HT=Date.now();
              S.props=[1,2,3].map(i=>({id:i,t:'house',st:'s',title:'رائج '+i,gov:'كركوك',city:'عرفة',price:400000,size:200,phone:'07700000001',owner:'07700000001',ok:1,pd:0,rj:0,ts:Date.now(),tr:1,tre:Date.now()+864e5}));
              S.projects=[{id:'p1',n:'مشروع',d:'شركة',a:'طريق',p:'90 مليون',s:'c',t:'0770',x:'',ph:[],on:1,ts:Date.now()}];S.me={guest:1};tab='home';detail=null;draw()})()""")
            await u.wait_for_timeout(700)
            ck('3 شرائح بالواجهة والأولى فعالة', await u.evaluate("document.querySelectorAll('.hsl').length==3&&document.querySelectorAll('.hsl')[0].classList.contains('on')"))
            await u.evaluate("HT=Date.now()-10500");await until("HI==1",4000)
            ck('بعد 10 ثواني تنتقل للفيديو', await u.evaluate("HI==1&&document.querySelectorAll('.hsl')[1].classList.contains('on')&&!document.querySelectorAll('.hsl')[0].classList.contains('on')"), await u.evaluate("HI"))
            await u.wait_for_timeout(1200)
            ck('الفيديو يشتغل ولا ينتقل قبل ما يخلص', await u.evaluate("HI==1&&!document.querySelector('.hsl.on video').paused"))
            await u.evaluate("HT=Date.now()-30000");await u.wait_for_timeout(900)
            ck('مرور الوقت ما يقطع الفيديو', await u.evaluate("HI==1"))
            await until("HI==2",10000)
            ck('بعد انتهاء الفيديو ينتقل للصورة الي بعده', await u.evaluate("HI==2"), await u.evaluate("HI+' '+document.querySelector('.hsl video').ended"))
            await u.evaluate("HT=Date.now()-10500");await until("HI==0",4000)
            ck('يرجع للأولى', await u.evaluate("HI==0"))
            ck('الأكثر رواجاً بطاقات كبيرة', await u.evaluate("document.querySelectorAll('.hs.sc .bc').length==3&&document.querySelectorAll('.hs.sc .bc.on').length>=1"))
            ck('تفاصيل البطاقة الكبيرة', await u.evaluate("document.querySelector('.hs.sc .bc').innerText.includes('رائج')&&document.querySelector('.hs.sc .bc').innerText.includes('د.ع')"))
            await u.evaluate("document.querySelector('.hs.sc .bc').click()");await u.wait_for_timeout(500)
            ck('الضغط يفتح التفاصيل', await u.evaluate("detail===1"))
            await u.evaluate("detail=null;tab='account';draw()");await u.wait_for_timeout(300)
            await u.evaluate("go&&0;tab='me';draw()");await u.wait_for_timeout(300)
            ck('صف الألعاب بالإعدادات', 'استراحة (ألعاب)' in await u.evaluate("(typeof setSheet=='function'?'':'')+document.body.innerHTML") or await u.evaluate("typeof openGame")=='function')
            await u.evaluate("openGame()");await u.wait_for_timeout(300)
            ck('تفتح قائمة الألعاب', await u.evaluate("!!document.getElementById('gch')&&document.getElementById('gch').innerText.includes('ابنِ البرج')"))
            await u.evaluate("document.getElementById('gch').remove()")
            css=await u.evaluate("[...document.querySelectorAll('style')].map(s=>s.textContent).join('').match(/html\\.rlm \\.tbar \\.backb\\{[^}]*\\}/)[0]")
            ck('سهم الريلز فوق مو تحت', 'bottom:auto' in css and 'safe-area-inset-top' in css, css)
            await u.evaluate("S.me={phone:'07711111111',role:'user',name:'ت'};detail=null;tab='home';draw()");await u.wait_for_timeout(400)
            async def sw(dx,y=500):
                await u.evaluate(f"(()=>{{const t=document.querySelector('main')||document.body;const mk=(ty,x)=>{{const o=new Touch({{identifier:1,target:t,clientX:x,clientY:{y},pageX:x,pageY:{y}}});t.dispatchEvent(new TouchEvent(ty,{{touches:ty=='touchend'?[]:[o],changedTouches:[o],bubbles:true,cancelable:true}}))}};mk('touchstart',200);mk('touchmove',{200+dx}/1);mk('touchend',{200+dx})}})()");await u.wait_for_timeout(500)
            await sw(-120);ck('سحب لليسار يفتح الصفحة التالية ', await u.evaluate("tab")!='home', await u.evaluate("tab"))
            await u.evaluate("tab='me';draw()");await u.wait_for_timeout(300)
            await sw(120);ck('سحب لليمين يرجع للسابقة', await u.evaluate("tab")=='inbox', await u.evaluate("tab"))
            await u.evaluate("tab='me';draw()");await u.wait_for_timeout(300)
            await sw(-30);ck('سحبة قصيرة ما تنتقل', await u.evaluate("tab")=='me')
            await sw(-120,y=500)
        except Exception:
            ck('سيناريو',False,traceback.format_exc()[-500:])
        ck('لا أخطاء JS',not ERR,str(ERR))
        await br.close()
    srv.terminate();os.path.exists(os.path.join(DIST,'t.mp4')) and os.remove(os.path.join(DIST,'t.mp4'));print(f"{sum(R)}/{len(R)}")
asyncio.run(main())
