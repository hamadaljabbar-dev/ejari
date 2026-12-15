"""Accessibility guard: clickable elements are keyboard-reachable, icon-only controls and inputs are named,
images have alt, sheets are dialogs, Escape closes them, Enter activates cards."""
import os, subprocess, sys, time, traceback, asyncio
from _browser import CHROME
from playwright.async_api import async_playwright
from _fixture import SETUP, PAGES
DIST = sys.argv[1]; PORT = sys.argv[2]; B = f'http://127.0.0.1:{PORT}/'
D = os.path.dirname(os.path.abspath(__file__))
MOCK = open(D + '/../tools/mock_supabase.js', encoding='utf-8').read() + '\n' + open(D + '/mock_ext.js', encoding='utf-8').read()
R = []; ERR = []
def ck(n, ok, d=''):
    R.append(bool(ok)); print(('PASS ' if ok else 'FAIL ') + n + (f' -- {d}' if d and not ok else ''), flush=True)

AUDIT = """(()=>{const bad={clickNoRole:[],noName:[],inputNoName:[],imgNoAlt:[]};
 document.querySelectorAll('[onclick]').forEach(e=>{if(!/^(BUTTON|A|INPUT|SELECT|TEXTAREA|SUMMARY|LABEL)$/.test(e.tagName)&&!e.getAttribute('role'))bad.clickNoRole.push((e.className||e.tagName).toString().slice(0,30));
  if(e.closest('#sht,.npp')&&0)return});
 document.querySelectorAll('button,a[href],[role=button]').forEach(e=>{if(e.offsetParent===null&&getComputedStyle(e).position!=='fixed')return;const n=(e.getAttribute('aria-label')||e.textContent||'').trim();if(!n)bad.noName.push((e.className||e.tagName).toString().slice(0,30)+'|'+(e.getAttribute('onclick')||'').slice(0,40))});
 document.querySelectorAll('input:not([type=hidden]):not([type=file]):not([type=checkbox]),textarea,select').forEach(e=>{if(e.hidden||e.offsetParent===null)return;const n=e.getAttribute('aria-label')||(e.id&&document.querySelector('label[for="'+e.id+'"]'))||e.closest('label');if(!n)bad.inputNoName.push((e.id||e.className||e.tagName).toString().slice(0,30))});
 document.querySelectorAll('img').forEach(i=>{if(!i.hasAttribute('alt'))bad.imgNoAlt.push(i.className||'img')});
 return {c:bad.clickNoRole.slice(0,4),n:bad.noName.slice(0,4),i:bad.inputNoName.slice(0,4),m:bad.imgNoAlt.slice(0,4)}})()"""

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
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        u = await ctx.new_page(); u.on('pageerror', lambda e: ERR.append(str(e)[:200]))
        await u.goto(B); await u.wait_for_timeout(700)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()"); await u.reload(); await u.wait_for_timeout(900)
        await u.evaluate(SETUP)
        for name, js in PAGES:
            try:
                await u.evaluate(js)
                # The application's mutation observer adds labels asynchronously.
                await u.wait_for_timeout(200)
                await u.wait_for_function("() => Object.values(" + AUDIT + ").every(items => !items.length)", timeout=8000)
                r = await u.evaluate(AUDIT)
                ck(f'a11y: {name}', not any(r.values()), r)
            except Exception as e:
                ck(f'a11y: {name}', False, str(e)[:160])
        try:
            await u.evaluate("NP=0;tab='home';detail=null;draw()"); await u.wait_for_timeout(500)
            await u.evaluate("sheet('gov')"); await u.wait_for_timeout(700)
            r = await u.evaluate("(()=>{const s=document.getElementById('sht');return [s.getAttribute('role'),s.getAttribute('aria-modal')]})()")
            ck('a11y: النافذة dialog + aria-modal', r == ['dialog', 'true'], r)
            await u.keyboard.press('Escape'); await u.wait_for_timeout(600)
            ck('a11y: Escape يغلق النافذة', await u.evaluate("!document.getElementById('sht')"))
            await u.evaluate("tab='home';detail=null;draw()")
            await u.wait_for_function("""document.querySelector('#list .card')?.tabIndex === 0""")
            r = await u.evaluate("(()=>{const c=document.querySelector('#list .card');c.focus();window.__o=0;const d=detail;return [c.getAttribute('role'),c.tabIndex,document.activeElement===c]})()")
            ck('a11y: البطاقة قابلة للتركيز بلوحة المفاتيح', r == ['button', 0, True], r)
            await u.keyboard.press('Enter'); await u.wait_for_timeout(500)
            ck('a11y: Enter على البطاقة يفتح الإعلان', await u.evaluate("!!detail"))
            await u.evaluate("toast('تجربة')"); await u.wait_for_timeout(500)
            ck('a11y: التنبيه role=status', await u.evaluate("(document.querySelector('.tst')||{getAttribute:()=>null}).getAttribute('role')") == 'status')
        except Exception:
            traceback.print_exc(); ck('a11y: keyboard exception', False)
        await br.close()
    srv.terminate()
    ck('no uncaught JS errors', not ERR, ERR[:3])
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)

asyncio.run(main())
