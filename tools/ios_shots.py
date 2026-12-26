"""App Store screenshots (6.7/6.9 inch, 1290x2796) of the App Store build with sample listings and drawn sample photos.
Usage: python3 tools/ios_shots.py dist-ios fastlane/screenshots/ar-SA"""
import asyncio, base64, os, subprocess, sys, time, urllib.parse
D = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, D + '/../tests')
from _browser import CHROME
from playwright.async_api import async_playwright
from _fixture import SETUP
from PIL import Image
DIST, OUT = sys.argv[1], sys.argv[2]; PORT = '8899'
MOCK = open(D + '/mock_supabase.js', encoding='utf-8').read() + '\n' + open(D + '/../tests/mock_ext.js', encoding='utf-8').read()

def svg(body, sky=('#8ecbf0', '#e9f6ff')):
    return ('data:image/svg+xml,' + urllib.parse.quote(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 800 600" width="1200" height="900"><defs><linearGradient id="s" x2="0" y2="1"><stop stop-color="{sky[0]}"/><stop offset="1" stop-color="{sky[1]}"/></linearGradient><linearGradient id="g" x2="1" y2="1"><stop stop-color="#bfe3f5"/><stop offset="1" stop-color="#5d93b3"/></linearGradient></defs><rect width="800" height="600" fill="url(#s)"/>{body}</svg>', safe=''))
R = lambda x, y, w, h, f, r=0, o=1: f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{f}" rx="{r}" opacity="{o}"/>'
palm = lambda x, y, s=1: f'<g transform="translate({x} {y}) scale({s})"><path d="M-7 0L-4-150H5L9 0z" fill="#8a6238"/>' + ''.join(f'<path d="M0-150Q{dx} {-150 + dy - 45} {dx * 1.9} {-150 + dy}Q{dx} {-150 + dy - 18} 0-150z" fill="{c}"/>' for dx, dy, c in ((-45, 20, '#3f8a45'), (45, 20, '#3f8a45'), (-32, 62, '#357a3c'), (32, 62, '#357a3c'), (-30, -25, '#4d9c50'), (30, -25, '#4d9c50'))) + '</g>'
win = lambda x, y, w=80, h=95: R(x - 6, y - 6, w + 12, h + 12, '#fff') + R(x, y, w, h, 'url(#g)') + R(x + w / 2 - 2, y, 4, h, '#fff')
def house(wall, trim, sky, floors=2):
    b = '<circle cx="660" cy="105" r="44" fill="#ffe9a0"/>' + R(0, 455, 800, 145, '#c9c3b6') + R(0, 455, 800, 26, '#a9b98a') + palm(95, 470, 1.35) + palm(730, 470, 1.1)
    t = 145 if floors == 2 else 260
    b += R(180, t, 440, 465 - t, wall) + R(165, t - 18, 470, 22, trim) + R(180, t, 130, 465 - t, trim, 0, .28)
    if floors == 2: b += win(215, 185) + win(370, 185, 190, 80) + R(350, 285, 230, 8, trim) + ''.join(R(355 + i * 20, 268, 4, 20, trim) for i in range(12)) + R(165, 298, 470, 12, trim)
    return svg(b + win(215, 340, 80, 80) + R(350, 330, 75, 135, '#5b3a22', 4) + R(410, 398, 7, 14, '#f2cb00') + R(460, 335, 140, 130, '#4a5560', 4) + ''.join(R(460, 350 + i * 22, 140, 3, '#6d7983') for i in range(6)) + R(0, 540, 800, 60, '#77777a') + ''.join(R(40 + i * 160, 566, 80, 7, '#f6f6f0') for i in range(5)), sky)
def flats():
    b = R(0, 480, 800, 120, '#8b8d90')
    for x, w, t, c in ((90, 250, 120, '#e9dcc3'), (370, 330, 70, '#f4efe4')):
        b += R(x, t, w, 400, c) + R(x - 8, t - 12, w + 16, 14, '#b48a4a')
        for r in range(5):
            for k in range(w // 80): b += win(x + 20 + k * 80, t + 25 + r * 72, 42, 40) + R(x + 12 + k * 80, t + 68 + r * 72, 58, 7, '#b48a4a')
    return svg(b + palm(355, 490, 1), ('#f8b86a', '#fff0d6'))
def room():
    return svg(R(0, 0, 800, 430, '#f3ece0') + R(0, 430, 800, 170, '#c69c6d') + ''.join(R(0, 430 + i * 34, 800, 2, '#b0875a') for i in range(5)) + win(90, 80, 200, 210) + R(60, 60, 30, 280, '#e3b23c') + R(296, 60, 30, 280, '#e3b23c') + R(410, 110, 130, 95, '#fff', 4) + R(420, 120, 110, 75, '#d58b52') + R(570, 110, 130, 95, '#fff', 4) + R(580, 120, 110, 75, '#5f8f8b') + R(330, 270, 400, 110, '#3f6b78', 24) + R(310, 330, 440, 100, '#4b7e8d', 22) + R(360, 300, 90, 70, '#f2cb00', 12) + R(610, 300, 90, 70, '#f7f3ea', 12) + '<ellipse cx="420" cy="520" rx="300" ry="50" fill="#a8412f"/><ellipse cx="420" cy="520" rx="240" ry="36" fill="#efd9b0"/>' + R(320, 470, 200, 16, '#6a4325', 6) + R(335, 486, 10, 45, '#6a4325') + R(495, 486, 10, 45, '#6a4325'))
def shop():
    return svg(R(0, 470, 800, 130, '#b9b4aa') + R(110, 110, 580, 370, '#d8cbb3') + R(110, 110, 580, 80, '#1c1c1c') + R(270, 135, 260, 30, '#f2cb00', 8) + ''.join(R(110 + i * 58, 190, 58, 46, '#f2cb00' if i % 2 else '#fff') for i in range(10)) + R(140, 250, 330, 200, 'url(#g)', 4) + R(300, 250, 6, 200, '#fff') + R(520, 250, 130, 230, '#6b8fa5', 4) + R(636, 360, 6, 40, '#fff') + palm(60, 490, 1.1))
def car(c, dark):
    w = lambda x: f'<circle cx="{x}" cy="430" r="55" fill="#1d1d1f"/><circle cx="{x}" cy="430" r="33" fill="#c9ced3"/><circle cx="{x}" cy="430" r="11" fill="#55595e"/>'
    return svg(R(0, 330, 800, 60, '#cdbb98') + R(0, 390, 800, 210, '#85878b') + '<ellipse cx="400" cy="485" rx="320" ry="18" fill="#000" opacity=".25"/>' + f'<path d="M85 430Q75 345 150 330L235 318Q300 232 400 230Q505 230 575 318L680 335Q725 345 722 430z" fill="{c}"/><path d="M85 430H722V405H85z" fill="{dark}"/><path d="M260 318Q312 255 392 252V318zM408 252Q490 254 545 318H408z" fill="url(#g)"/>' + R(420, 345, 40, 8, dark, 4) + R(270, 345, 40, 8, dark, 4) + R(690, 352, 28, 20, '#ffe9a0', 6) + R(88, 356, 22, 20, '#d63b2f', 6) + w(210) + w(590), ('#f7c98b', '#fff3df'))

IMG = dict(h1=house('#efe3cc', '#b9803a', ('#7cc3ee', '#eaf7ff')), h2=house('#f7f4ee', '#4b5964', ('#f7b267', '#ffeed3')), h3=house('#e6cfae', '#8b5a2b', ('#8ecbf0', '#f2faff'), 1), fl=flats(), rm=room(), sh=shop(), c1=car('#f4f5f6', '#cfd4d8'), c2=car('#2b2f36', '#15181c'), c3=car('#b3261e', '#7c1610'), c4=car('#9aa3ab', '#6e767d'))
DATA = """I=>{const n=Date.now(),T='07799999999',O='07711111111',mk=(id,t,title,city,price,size,ph,x)=>Object.assign({id,t,pp:'rent',gov:'كركوك',city,price,size,ok:1,pd:0,st:'a',owner:O,phone:'07700000000',title,pt:'f',wa:'o',el:'o',rm:3,ts:n-id*36e5,photo:I[ph[0]],photos:ph.map(k=>I[k])},x||{});
S.users=[{phone:O,name:'زيد الكركوكي',un:'zaid'},{phone:T,name:'سارة',un:'sara',fv:[1]}];S.me=Object.assign(S.me,{name:'سارة',un:'sara',photo:''});
S.props=[mk(1,'house','بيت طابقين بموقع هادئ قرب الخدمات','الواسطي',750000,200,['h1','rm','h3'],{desc:'بيت طابقين نظيف وجاهز للسكن. ثلاث غرف نوم، استقبال واسع، هول، مطبخ مجهّز وكراج لسيارة. قريب من المدارس والأسواق.'}),mk(2,'apt','شقة حديثة بالطابق الثاني','عرفة',450000,120,['fl','rm']),mk(3,'house','بيت ركن بواجهة جديدة','تسعين',900000,250,['h2','rm']),mk(4,'shop','محل على شارع رئيسي','القلعة',600000,45,['sh']),mk(5,'house','بيت طابق واحد مع حديقة','الحرية',500000,180,['h3','rm'])];
S.dm={['1|'+T]:[{f:T,t:'السلام عليكم، البيت بعده متوفر؟',ts:n-9e5,k:'1|'+T,a:O,b:T},{f:O,t:'وعليكم السلام، إي متوفر وجاهز للسكن',ts:n-84e4,k:'1|'+T,a:O,b:T},{f:T,t:'ممكن أشوفه باچر العصر؟',ts:n-6e5,k:'1|'+T,a:O,b:T},{f:O,t:'أكيد، الساعة 4 تناسبك؟',ts:n-54e4,k:'1|'+T,a:O,b:T},{f:T,t:'ممتاز، نلتقي الساعة 4',ts:n-5e5,k:'1|'+T,a:O,b:T}]};S.nt=[];S.wt=[];S.projects=[];
const c=(id,mk,md,yr,p,km,ar,ph)=>({id,u:O,mk,md,yr,p,cu:'u',km,ar,g:'كركوك',fu:'b',gb:'a',cd:'f',st:'a',ph:[I[ph]],ts:n});CR.l=[c('a','تويوتا','كورولا',2021,16500,62000,'الواسطي','c1'),c('b','كيا','سبورتج',2020,17800,71000,'عرفة','c2'),c('c','هيونداي','النترا',2019,12900,88000,'تسعين','c3'),c('d','نيسان','صني',2022,13500,35000,'الحرية','c4')];CR.ok=1;CR.t=n+9e9;
const j=(id,t,co,ty,wt,ar,sl)=>({id,u:O,t,co,ty,wt,g:'كركوك',ar,sl,ts:n,ex:n+9e8,d:''});JB.l=[Object.assign(j('a','محاسب','شركة تجارية','f','company','الواسطي'),{theme:'gold'}),Object.assign(j('b','موظفة استقبال','عيادة أسنان','p','clinic','عرفة'),{theme:'sea'}),Object.assign(j('c','بائع','محل ملابس','f','shop','القلعة'),{theme:'plum'})];JB.ok=1;JB.t=n+9e9;HXL=1}"""
SHOTS = [('1_home', "F.pp='rent';F.t='';tab='home';detail=null;draw()", 0), ('2_detail', 'detail=1;draw()', 0), ('3_list', "detail=null;F.t='house';F.g='كركوك';tab='home';draw();const g=document.querySelector('.gr,.mkg,.card.cx');g&&g.scrollIntoView();scrollBy(0,-90)", 1), ('4_cars', "F.t='';tab='car';detail=null;draw();const c=document.getElementById('crl');c&&c.scrollIntoView();scrollBy(0,-90)", 1), ('5_jobs', "tab='jobs';detail=null;draw()", 0), ('6_chat', "dmk='1|07799999999';tab='dm';detail=null;draw()", 2)]

async def main():
    os.makedirs(OUT, exist_ok=True)
    srv = subprocess.Popen(['python3', '-m', 'http.server', PORT, '--bind', '127.0.0.1'], cwd=DIST, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(1)
    try:
        async with async_playwright() as p:
            br = await p.chromium.launch(executable_path=CHROME, args=['--no-sandbox'])
            c = await br.new_context(viewport={'width': 430, 'height': 932}, device_scale_factor=3, is_mobile=True, has_touch=True, service_workers='block', color_scheme='light', reduced_motion='reduce')
            await c.route('**/*', lambda r: r.continue_() if r.request.url.startswith((f'http://127.0.0.1:{PORT}', 'data:', 'blob:')) else r.abort())
            await c.route('**/vendor/supabase.js', lambda r: r.fulfill(status=200, content_type='application/javascript', body=MOCK))
            fd = os.environ.get('FONTS', '')  # optional: folder with the @fontsource packages when Google Fonts is not reachable
            css = ''
            for pk, fam in (('ibm-plex-sans-arabic', 'IBM Plex Sans Arabic'), ('noto-kufi-arabic', 'Noto Kufi Arabic'), ('noto-sans-arabic', 'Noto Sans Arabic')):
                for w in (400, 500, 600, 700, 800):
                    for sub, rng in (('arabic', 'U+0600-06FF,U+0750-077F,U+FB50-FDFF,U+FE70-FEFF'), ('latin', 'U+0000-00FF,U+2000-206F')):
                        f = f'{fd}/{pk}/files/{pk}-{sub}-{w}-normal.woff2'
                        if fd and os.path.exists(f): css += "@font-face{font-family:'%s';font-weight:%d;src:url(data:font/woff2;base64,%s);unicode-range:%s}" % (fam, w, base64.b64encode(open(f, 'rb').read()).decode(), rng)
            await c.route('**/fonts.googleapis.com/**', lambda r: r.fulfill(status=200, content_type='text/css', body=css) if css else r.continue_())
            await c.route('**/fonts.gstatic.com/**', lambda r: r.continue_())
            await c.add_init_script("window.Capacitor={isNativePlatform:()=>true,Plugins:{}}")
            u = await c.new_page(); await u.goto(f'http://127.0.0.1:{PORT}/'); await u.wait_for_timeout(900)
            await u.evaluate(SETUP); await u.reload(); await u.wait_for_timeout(900); await u.evaluate(SETUP)
            await u.evaluate(f'({DATA})', IMG)
            for name, js, keep in SHOTS:
                await u.evaluate('()=>{' + ('' if keep else 'scrollTo(0,0);') + js + '}'); await u.wait_for_timeout(1300)
                if keep != 1: await u.evaluate('scrollTo(0,0)')
                await u.evaluate("document.querySelectorAll('.tst,.toast,.fxbn').forEach(x=>x.remove())"); await u.wait_for_timeout(300)
                f = f'{OUT}/{name}.png'; await u.screenshot(path=f); im = Image.open(f).convert('RGB'); assert im.size == (1290, 2796), im.size; im.save(f)
            await br.close()
    finally: srv.terminate()
asyncio.run(main())
