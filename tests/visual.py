"""Visual snapshot harness (used for the CSS refactor safety net).
Usage: python3 tests/visual.py <dist> <port> <outdir>   -> writes one PNG per scenario.
Compare two runs with: python3 scripts/vdiff.py <base_dir> <new_dir>
Deterministic: fixed clock, fixed Math.random, animations/transitions off, fonts blocked."""
import os, subprocess, sys, time, asyncio
from playwright.async_api import async_playwright
from _fixture import SETUP, PAGES
DIST = sys.argv[1]; PORT = sys.argv[2]; OUT = sys.argv[3]
B = f'http://127.0.0.1:{PORT}/'
D = os.path.dirname(os.path.abspath(__file__))
MOCK = open(D + '/../tools/mock_supabase.js', encoding='utf-8').read() + '\n' + open(D + '/mock_ext.js', encoding='utf-8').read()
FREEZE = "(()=>{const f=1796000000000,D=Date;Date=class extends D{constructor(...a){a.length?super(...a):super(f)}static now(){return f}};Math.random=()=>0.42})()"
NOANIM = "*,*::before,*::after{animation:none!important;transition:none!important;caret-color:transparent!important}.tst{display:none!important}.ft{visibility:hidden!important}"
EXTRA = [
    ('sheet-gov', "tab='home';NP=0;detail=null;draw();sheet('gov')"),
    ('sheet-filters', "tab='home';NP=0;detail=null;draw();fOpen()"),
    ('sheet-lang', "tab='home';NP=0;detail=null;draw();langSheet()"),
    ('sheet-project', "tab='home';NP=0;detail=null;draw();projView(1)"),
    ('fab-menu', "tab='home';NP=0;detail=null;FABO=1;draw()"),
    ('wants-empty', "S.wt=[];tab='wants';NP=0;detail=null;draw()"),
    ('fav-empty', "S.users[1].fv=[];S.fv={};tab='fav';detail=null;draw()"),
    ('login', "S.me=null;LG=true;LGM='in';SU={};tab='home';draw()"),
    ('login-signup-code', "S.me=null;LG=true;LGM='up';SU={sent:1,phone:'07701234567',purpose:'signup',t:1796000000000};draw()"),
    ('onboarding-lang', "S.me=null;LG=false;OBS=1;OBI=0;draw()"),
    ('onboarding-slide', "S.me=null;LG=false;OBS=1;OBI=1;OBN=1;draw()"),
]
EXT = """(()=>{const b=S.props[0],n=1796000000000;S.props.push(Object.assign({},b,{id:6,pin:1,pe:n+9e8,title:'إعلان مثبّت قرب السوق'}),Object.assign({},b,{id:7,pv:1,title:'عائلة خاصة'}),Object.assign({},b,{id:8,tr:1,tre:0,st:'u',title:'غير متاح'}),Object.assign({},b,{id:9,st:'s',title:'مباع'}),Object.assign({},b,{id:10,pp:'sale',sd:'m',wa:'',el:'',price:90000000,title:'بيت للبيع'}));
 S.wt=['r','b','g','p','o','y',''].map((c,i)=>({id:'c'+i,u:'07711111111',ok:1,pd:0,rj:0,ts:n,rn:n,g:'كركوك',cs:['الواسطي'],t:'house',max:300000,rm:2,wh:'now',note:'ملاحظة',bg:c}));
 S.projects=[{id:1,n:'مجمع الأمل',a:'طريق بغداد',d:'النور',p:'من 85 مليون',s:'c',ts:3,on:1,ph:[]},{id:2,n:'برج كركوك',a:'الواسطي',d:'الرافدين',p:'من 120 مليون',s:'r',ts:2,on:1,ph:[]},{id:3,n:'حي الورود',a:'رحيماوة',d:'الأفق',p:'من 70 مليون',s:'s',ts:1,on:1,ph:[]}];
 S.dm[Object.keys(S.dm)[0]].push({f:'07711111111',wa:'req',ts:n-1e3,k:Object.keys(S.dm)[0],a:'07711111111',b:'07799999999'});})()"""
EXTRA2 = [
    ('home-extra', "tab='home';NP=0;detail=null;F.t='';draw()"),
    ('detail-private', "detail=7;draw()"),
    ('detail-sale', "F.pp='sale';detail=10;draw()"),
    ('detail-sold', "detail=9;draw()"),
    ('wants-colors', "NP=0;tab='wants';detail=null;draw()"),
    ('inbox-new', "S.rd=[];tab='inbox';detail=null;draw()"),
    ('dm-whatsapp', "dmk=Object.keys(S.dm)[0];tab='dm';detail=null;draw()"),
    ('mine-extra', "tab='mine';detail=null;draw()"),
    ('lang-tr-home', "S.lang='tr';tab='home';detail=null;NP=0;draw()"),
    ('lang-tr-detail', "S.lang='tr';detail=1;draw()"),
    ('lang-tr-chat', "S.lang='tr';dmk=Object.keys(S.dm)[0];tab='dm';detail=null;draw()"),
    ('lang-en-account', "S.lang='en';tab='me';detail=null;draw()"),
    ('lang-ku-inbox', "S.lang='ku';tab='inbox';detail=null;draw()"),
]
RESET = "PJT=1796000000000;HXI=0;clearInterval(HXT);OBS=0;OBI=0;LG=false;SU={};FABO=0;NP=0;WE=null;try{closeSheet(1)}catch(_){}"

async def main():
    os.makedirs(OUT, exist_ok=True)
    srv = subprocess.Popen(['python3', '-m', 'http.server', PORT, '--bind', '127.0.0.1'], cwd=DIST, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(1)
    async with async_playwright() as p:
        br = await p.chromium.launch(executable_path=os.environ.get('CHROME', '/usr/bin/google-chrome'), args=['--no-sandbox'])
        ctx = await br.new_context(viewport={'width': 390, 'height': 844}, service_workers='block', reduced_motion='reduce')
        await ctx.add_init_script(FREEZE)
        async def rsb(r):
            if 'supabase' in r.request.url: await r.fulfill(status=200, content_type='application/javascript', body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb)
        await ctx.route('**/fonts.g*/**', lambda r: r.abort()); await ctx.route('**/unpkg.com/**', lambda r: r.abort())
        ctx.set_default_timeout(10000)
        u = await ctx.new_page()
        await u.goto(B); await u.wait_for_timeout(600)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()"); await u.reload(); await u.wait_for_timeout(800)
        await u.add_style_tag(content=NOANIM)
        for theme in ('light', 'dark'):
            for fx in (0, 1):
                await u.evaluate(SETUP)
                await u.evaluate(f"S.theme='{theme}';S.fx={fx};S.lang='ar';clearInterval(HXT)")
                scen = [(n, j) for n, j in PAGES + EXTRA + EXTRA2 if fx == 0 or n in ('home', 'home-sale-tab', 'home-extra', 'notifications panel', 'sheet-gov', 'fab-menu')]
                for name, js in scen:
                    try:
                        await u.evaluate(SETUP); await u.evaluate(EXT); await u.evaluate(f"S.theme='{theme}';S.fx={fx};S.lang='ar';{RESET}")
                        await u.evaluate(js); await u.wait_for_timeout(900 if name.startswith('sheet') or name == 'fab-menu' else 300)
                        await u.evaluate("clearInterval(HXT);if(document.getElementById('hxban')){HXI=0;hxGo(0)}document.querySelectorAll('.hs.sc').forEach(r=>scOn(r));window.scrollTo(0,0)")
                        fn = f"{OUT}/{theme}-fx{fx}-{name.replace(' ', '_').replace('(', '').replace(')', '').replace('/', '_')}.png"
                        await u.screenshot(path=fn, full_page=True)
                    except Exception as e:
                        print('ERR', theme, fx, name, str(e)[:100])
        await br.close()
    srv.terminate()
    print('shots', len(os.listdir(OUT)))

asyncio.run(main())
