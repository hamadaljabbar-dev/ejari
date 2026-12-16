"""Structure / layout guard: every main screen must render without JS errors, without
horizontal overflow on narrow phones, and with sane DOM structure (regressions we have hit:
a stray </div> that ejected reels from their scroll container, and a 2-column grid that
overflowed the screen)."""
import os, subprocess, sys, time, traceback, asyncio
from _browser import CHROME
from playwright.async_api import async_playwright
DIST = sys.argv[1]; PORT = sys.argv[2]; B = f'http://127.0.0.1:{PORT}/'
D = os.path.dirname(os.path.abspath(__file__))
MOCK = open(D + '/../tools/mock_supabase.js', encoding='utf-8').read() + '\n' + open(D + '/mock_ext.js', encoding='utf-8').read()
R = []; ERR = []

def ck(n, ok, d=''):
    R.append(bool(ok)); print(('PASS ' if ok else 'FAIL ') + n + (f' -- {d}' if d and not ok else ''), flush=True)

from _fixture import SETUP, PAGES

async def main():
    srv = subprocess.Popen(['python3', '-m', 'http.server', PORT, '--bind', '127.0.0.1'], cwd=DIST, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(1)
    async with async_playwright() as p:
        br = await p.chromium.launch(executable_path=CHROME, args=['--no-sandbox'])
        for W, H in ((320, 640), (360, 740), (412, 860)):
            ctx = await br.new_context(viewport={'width': W, 'height': H}, service_workers='block')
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
            try: await u.evaluate(SETUP)
            except Exception: traceback.print_exc(); ck(f'[{W}] setup', False); continue
            for name, js in PAGES:
                try:
                    n0 = len(ERR)
                    await u.evaluate(js); await u.wait_for_timeout(450)
                    r = await u.evaluate("""(()=>{const de=document.documentElement,over=[...document.querySelectorAll('#app *,#tb *,#nav *')].filter(e=>{if(e.closest('.hs,.pjm,.dsm,.gs,.rl,.dqk,.chips,.stk,.hxf,.hxc,.npp,#sht,[data-hs],.tpk,.rmk,pre,table'))return false;const r=e.getBoundingClientRect();return r.width>0&&(r.right>innerWidth+2||r.left<-2)}).slice(0,3).map(e=>e.className||e.tagName);return {sw:de.scrollWidth,iw:innerWidth,over,len:document.getElementById('app').innerText.length}})()""")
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
