import os
"""Support-chat privacy: two customers + an admin account used inside the customer app."""
import asyncio, subprocess, sys, time
from _browser import CHROME
from playwright.async_api import async_playwright
DIST = sys.argv[1]; PORT = sys.argv[2]; B = f'http://127.0.0.1:{PORT}/'
MOCK = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','tools','mock_supabase.js'), encoding='utf-8').read() + '\n' + open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'mock_ext.js'), encoding='utf-8').read()
R = []
def ck(name, ok, d=''):
    R.append(ok); print(('PASS ' if ok else 'FAIL ') + name + (f' -- {d}' if d and not ok else ''), flush=True)
async def main():
    srv = subprocess.Popen(['python3', '-m', 'http.server', PORT, '--bind', '127.0.0.1'], cwd=DIST, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(1)
    async with async_playwright() as p:
        br = await p.chromium.launch(executable_path=CHROME, args=['--no-sandbox'])
        ctx = await br.new_context(viewport={'width': 390, 'height': 844}, service_workers='block')
        async def rsb(r):
            if 'supabase' in r.request.url: await r.fulfill(status=200, content_type='application/javascript', body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb); await ctx.route('**/fonts.g*/**', lambda r: r.abort())
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        u = await ctx.new_page(); W = lambda ms=700: u.wait_for_timeout(ms)
        await u.goto(B); await W(900)
        await u.evaluate("localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')"); await u.reload(); await W(900)
        async def signup(name, ph):
            await u.evaluate("goLogin();LGM='up';SU={};draw()"); await W(300)
            await u.fill('#su_n', name); await u.fill('#ph', ph); await u.click('button:has-text("إرسال رمز التحقق")'); await W(700)
            code = await u.evaluate(f"JSON.parse(localStorage.MOCKDB).otp['{ph}'].code")
            await u.fill('#otp', code); await u.fill('#pw', '123456'); await u.click('button:has-text("إنشاء الحساب")'); await W(1800)
        async def login(ph, pw):
            await u.evaluate("LGM='in';SU={};goLogin()"); await W(300); await u.fill('#ph', ph); await u.fill('#pw', pw); await u.click('button:text-is("دخول")'); await W(1800)
        async def say(t):
            await u.evaluate("go('chat')"); await W(400); await u.fill('#mi', t); await u.click('button:has-text("إرسال")'); await W(1200)
        await signup('علي', '07711111111'); await say('سر علي: رقم حسابي 123')
        await u.evaluate("go('out')"); await W(900)
        await signup('سارة', '07722222222'); await say('سر سارة: عنواني عرفة')
        await u.evaluate("go('chat')"); await W(500)
        txt = await u.inner_text('#app')
        ck('سارة ما تشوف رسالة علي بشاشة الدعم', 'سر علي' not in txt, txt[:200])
        ck('سارة ما توصلها بيانات محادثة علي', await u.evaluate("!Object.keys(S.chats).some(k=>k!=='07722222222')"), await u.evaluate("Object.keys(S.chats)"))
        await u.evaluate("go('out')"); await W(900)
        # the owner's admin account used inside the customer app
        await login('07705020400', '0770')
        await u.evaluate("go('chat')"); await W(600)
        txt = await u.inner_text('#app')
        ck('حساب المدير داخل تطبيق المستخدم ما يعرض محادثات الناس', 'سر علي' not in txt and 'سر سارة' not in txt and 'المحادثات' not in txt.split('\n')[0:3].__str__(), txt[:200])
        ck('حساب المدير داخل تطبيق المستخدم يشوف محادثته الخاصة ويا الدعم', 'الدعم الفني' in txt, txt[:120])
        await br.close()
    srv.terminate(); print('TOTAL', len(R), 'PASS', sum(R))
asyncio.run(main())
