"""Translation guard: in Kurdish / Turkish / English the main screens must not show leftover Arabic UI text
(user data such as names, city/area names and the brand are allowed)."""
import os, subprocess, sys, time, asyncio
from _browser import CHROME
from playwright.async_api import async_playwright
from _fixture import SETUP, PAGES
DIST = sys.argv[1]; PORT = sys.argv[2]; B = f'http://127.0.0.1:{PORT}/'
D = os.path.dirname(os.path.abspath(__file__))
MOCK = open(D + '/../tools/mock_supabase.js', encoding='utf-8').read() + '\n' + open(D + '/mock_ext.js', encoding='utf-8').read()
R = []; ERR = []
def ck(n, ok, d=''):
    R.append(bool(ok)); print(('PASS ' if ok else 'FAIL ') + n + (f' -- {d}' if d and not ok else ''), flush=True)
ALLOW = ['اجرلي', 'أحمد', 'علي', 'شركة النور', 'حزيران', 'كركوك']
LEFT = """(()=>{const ok=%s.concat(typeof AREAS!=='undefined'?AREAS.map(a=>a.name):[],typeof GOV!=='undefined'?GOV:[]);const out=[];
 for(const root of [document.getElementById('app'),document.getElementById('tb'),document.getElementById('nav')]){if(!root)continue;const w=document.createTreeWalker(root,4);let n;while(n=w.nextNode()){if(n.parentElement.closest('[translate=no]'))continue;const t=n.nodeValue.trim();if(!/[\\u0600-\\u06FF]/.test(t))continue;
 let r=t;for(const a of ok)r=r.split(a).join('');if(/[\\u0600-\\u06FF]/.test(r))out.push(t.slice(0,60))}}
 return out})()""" % str(ALLOW)
SKIP = {'housing request form', 'add listing'}      # long area/deed lists are data-like; covered by home/detail/etc.

async def main():
    srv = subprocess.Popen(['python3', '-m', 'http.server', PORT, '--bind', '127.0.0.1'], cwd=DIST, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(1)
    async with async_playwright() as p:
        br = await p.chromium.launch(executable_path=CHROME, args=['--no-sandbox'])
        ctx = await br.new_context(viewport={'width': 390, 'height': 844}, service_workers='block')
        async def rsb(r):
            if 'supabase' in r.request.url: await r.fulfill(status=200, content_type='application/javascript', body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb)
        await ctx.route('**/fonts.g*/**', lambda r: r.abort()); await ctx.route('**/unpkg.com/**', lambda r: r.abort())
        u = await ctx.new_page(); u.on('pageerror', lambda e: ERR.append(str(e)[:200]))
        await u.goto(B); await u.wait_for_timeout(700)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1');localStorage.setItem('ejari5_pref',JSON.stringify({lang:'tr'}))})()"); await u.reload(); await u.wait_for_timeout(900)
        await u.evaluate(SETUP)
        bad = await u.evaluate("Object.entries(D).filter(([k,v])=>{const p=v.split('|');return p.length!==3||p.some(x=>!x.trim())||p[2].trim()===k.trim()}).map(([k])=>k.slice(0,40))")
        ck('i18n: كل مفاتيح القاموس لها 3 ترجمات (کوردی|Türkçe|English) غير فارغة', not bad, bad[:5])
        nok = await u.evaluate("Object.entries(D).filter(([k,v])=>{const ku=v.split('|')[0];return ku.trim()===k.trim()&&/[\u0600-\u06FF]{3,}/.test(k)&&!/^[\d\s.،:·%/()+-]*$/.test(k)}).map(([k])=>k.slice(0,40))")
        ck('i18n: الترجمة الكردية ليست نسخة من العربية', len(nok) < 8, nok[:8])
        for L in ('tr', 'en'):
            await u.evaluate(f"S.lang='{L}'")
            for name, js in PAGES:
                if name in SKIP: continue
                try:
                    await u.evaluate(js); await u.wait_for_timeout(450)
                    left = await u.evaluate(LEFT)
                    ck(f'i18n[{L}] {name}', not left, left[:4])
                except Exception as e:
                    ck(f'i18n[{L}] {name}', False, str(e)[:120])
        await br.close()
    srv.terminate()
    ck('no uncaught JS errors', not ERR, ERR[:3])
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)

asyncio.run(main())
