"""Structure / layout guard: every main screen must render without JS errors, without
horizontal overflow on narrow phones, and with sane DOM structure (regressions we have hit:
a stray </div> that ejected reels from their scroll container, and a 2-column grid that
overflowed the screen)."""
import os, subprocess, sys, time, traceback, asyncio
from playwright.async_api import async_playwright
DIST = sys.argv[1]; PORT = sys.argv[2]; B = f'http://127.0.0.1:{PORT}/'
D = os.path.dirname(os.path.abspath(__file__))
MOCK = open(D + '/../tools/mock_supabase.js', encoding='utf-8').read() + '\n' + open(D + '/mock_ext.js', encoding='utf-8').read()
R = []; ERR = []

def ck(n, ok, d=''):
    R.append(bool(ok)); print(('PASS ' if ok else 'FAIL ') + n + (f' -- {d}' if d and not ok else ''), flush=True)

SETUP = """(()=>{window.pull=async()=>0;window.pullSoon=()=>{};const n=Date.now(),T='07799999999',O='07711111111',img='data:image/svg+xml,%3Csvg xmlns=%22http://www.w3.org/2000/svg%22 width=%22400%22 height=%22300%22%3E%3Crect fill=%22%23789%22 width=%22400%22 height=%22300%22/%3E%3C/svg%3E';
 const mk=(id,t,x)=>Object.assign({id,t,pp:'rent',gov:'كركوك',city:'حزيران',price:200000,size:635,ok:1,pd:0,st:'a',owner:O,phone:'07701234567',title:'بيت ركن قرب الحي الصناعي بكركوك الجديدة',pt:'o',wa:'o',el:'o',ts:n,photo:img,photos:[img,img],desc:'وصف طويل للعقار '.repeat(8)},x||{});
 S.me={phone:T,name:'أحمد',un:'ahmad',role:'user'};S.users=[{phone:O,name:'علي المؤجر',un:'ali'},{phone:T,name:'أحمد',un:'ahmad',fv:[1]}];
 S.props=[mk(1,'house'),mk(2,'apt',{owner:T,st:'r'}),mk(3,'shop',{vid:'data:video/mp4;base64,AAAA'}),mk(4,'house',{vid:'data:video/mp4;base64,AAAA',pt:'f'}),mk(5,'apt',{pp:'sale',price:90000000,sd:'m',vid:'data:video/mp4;base64,AAAA'})];
 S.projects=[{id:1,n:'مجمع الأمل السكني',a:'طريق بغداد',d:'شركة النور',p:'من 85 مليون',s:'c',ts:3,on:1,ph:[]}];
 S.dm={['1|'+T]:[{f:T,t:'هل العقار متوفر؟',ts:n-6e4,k:'1|'+T,a:O,b:T},{f:O,t:'نعم متوفر',ts:n-3e4,k:'1|'+T,a:O,b:T}]};S.rd=[];S.chats={};
 S.wt=[{id:'1',u:O,ok:1,pd:0,rj:0,ts:n,rn:n,g:'كركوك',cs:['الواسطي'],t:'house',ty:['house','apt'],max:300000,rm:2,wh:'now',note:'عائلة صغيرة'},{id:'2',u:T,ok:0,pd:1,rj:0,ts:n,g:'كركوك',cs:[],t:'',max:'',rm:'',wh:'month',note:''}];
 S.nt=[{k:'l',to:T,from:O,pid:2,ts:n-6e4},{k:'v',to:T,from:O,pid:2,ts:n-12e4},{k:'m',to:T,from:O,pid:2,ts:n-18e4}];S.ss=[];S.ap=[];
 localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1');localStorage.ejari_rvh=1;HXL=1;F.g='كركوك';F.t='';F.q='';F.max='';S.hv=0;})()"""

# (label, js to show the screen)
PAGES = [
    ('home', "tab='home';detail=null;NP=0;draw()"),
    ('home-sale-tab', "F.pp='sale';tab='home';detail=null;draw()"),
    ('detail', "F.pp='rent';detail=1;draw()"),
    ('detail-own', "detail=2;draw()"),
    ('profile (2-col grid)', "detail=null;PV='07711111111';tab='prof';draw()"),
    ('favourites (2-col grid)', "detail=null;tab='fav';draw()"),
    ('reels', "tab='reels';draw()"),
    ('inbox', "tab='inbox';draw()"),
    ('chat', "dmk='1|07799999999';tab='dm';draw()"),
    ('notifications panel', "tab='home';NP=1;draw()"),
    ('housing requests', "NP=0;tab='wants';draw()"),
    ('my housing requests', "tab='wmine';draw()"),
    ('housing request form', "WE=null;tab='wantf';draw()"),
    ('add listing', "tab='add';draw()"),
    ('account', "tab='me';draw()"),
    ('settings', "tab='set';draw()"),
    ('my listings', "tab='mine';draw()"),
    ('about', "tab='about';draw()"),
    ('contact', "tab='contact';draw()"),
]

async def main():
    srv = subprocess.Popen(['python3', '-m', 'http.server', PORT, '--bind', '127.0.0.1'], cwd=DIST, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(1)
    async with async_playwright() as p:
        br = await p.chromium.launch(executable_path=os.environ.get('CHROME', '/usr/bin/google-chrome'), args=['--no-sandbox'])
        for W, H in ((320, 640), (360, 740), (412, 860)):
            ctx = await br.new_context(viewport={'width': W, 'height': H}, service_workers='block')
            async def rsb(r):
                if 'supabase' in r.request.url: await r.fulfill(status=200, content_type='application/javascript', body=MOCK)
                else: await r.abort()
            await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb)
            await ctx.route('**/fonts.g*/**', lambda r: r.abort()); await ctx.route('**/unpkg.com/**', lambda r: r.abort())
            ctx.set_default_timeout(8000)
            u = await ctx.new_page(); u.on('pageerror', lambda e: ERR.append(str(e)[:200]))
            await u.goto(B); await u.wait_for_timeout(700)
            await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()"); await u.reload(); await u.wait_for_timeout(900)
            try: await u.evaluate(SETUP)
            except Exception: traceback.print_exc(); ck(f'[{W}] setup', False); continue
            for name, js in PAGES:
                try:
                    n0 = len(ERR)
                    await u.evaluate(js); await u.wait_for_timeout(450)
                    r = await u.evaluate("""(()=>{const de=document.documentElement,over=[...document.querySelectorAll('#app *,#tb *,#nav *')].filter(e=>{if(e.closest('.hs,.mq,.dsm,.gs,.rl,.dqk,.chips,.stk,.hxf,.hxc,.npp,#sht,[data-hs],.tpk,.rmk,pre,table'))return false;const r=e.getBoundingClientRect();return r.width>0&&(r.right>innerWidth+2||r.left<-2)}).slice(0,3).map(e=>e.className||e.tagName);return {sw:de.scrollWidth,iw:innerWidth,over,len:document.getElementById('app').innerText.length}})()""")
                    ok = r['sw'] <= r['iw'] + 1 and not r['over'] and r['len'] > 3 and len(ERR) == n0
                    ck(f'[{W}px] {name}', ok, r if len(ERR) == n0 else ERR[n0:])
                except Exception as e:
                    ck(f'[{W}px] {name}', False, str(e)[:160])
            # reels: every reel must be a direct child of the scroll container, and it must scroll
            try:
                await u.evaluate("tab='reels';draw()"); await u.wait_for_timeout(400)
                r = await u.evaluate("(()=>{const rl=document.querySelector('.rl');return [document.querySelectorAll('.rv:not(.radv)').length,rl.querySelectorAll(':scope > .rv:not(.radv)').length,rl.scrollHeight>rl.clientHeight]})()")
                ck(f'[{W}px] reels inside scroll container', r == [3, 3, True], r)
            except Exception as e:
                ck(f'[{W}px] reels inside scroll container', False, str(e)[:160])
            await ctx.close()
        await br.close()
    srv.terminate()
    ck('no uncaught JS errors', not ERR, ERR[:3])
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)

asyncio.run(main())
