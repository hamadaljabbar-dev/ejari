"""Sentry reporting: off without a DSN, sends a scrubbed envelope with one, ignores bad DSNs, caps volume, admin field validates."""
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
        sent=[]
        async def sen(r):
            sent.append((r.request.url,r.request.post_data or ''));await r.fulfill(status=200,body='{}')
        await ctx.route('**/*.ingest.sentry.io/**',sen)
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        u=await ctx.new_page();u.on('pageerror',lambda e:ERR.append(str(e)[:200]))
        await u.goto(B);await u.wait_for_timeout(800)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await u.reload();await u.wait_for_timeout(1000)
        try:
            await u.evaluate("S.cfg.sentryDsn='';logErr('boom no dsn','a.js:1')");await u.wait_for_timeout(400)
            ck('بدون DSN: لا يرسل شي', not sent, sent)
            await u.evaluate("S.cfg.sentryDsn='http://abc@evil.com/1';logErr('boom bad dsn','a.js:1')");await u.wait_for_timeout(400)
            ck('DSN غير صحيح (غير https/غير مطابق): يتجاهل', not sent, sent)
            await u.evaluate("S.cfg.sentryDsn='https://abc123@o99.ingest.sentry.io/42';S.me={phone:'07712345678',name:'سري'};logErr('boom real','app.js:9')");await u.wait_for_timeout(600)
            ck('مع DSN: يرسل envelope لعنوان Sentry الصحيح', len(sent)==1 and sent[0][0].startswith('https://o99.ingest.sentry.io/api/42/envelope/') and 'sentry_key=abc123' in sent[0][0], sent[:1])
            body=sent[0][1] if sent else ''
            ln=body.split('\n');ev=json.loads(ln[2]) if len(ln)>=3 else {}
            ck('الحدث يحمل الرسالة والإصدار', ev.get('message')=='boom real' and str(ev.get('release','')).startswith('ejari@'), ev)
            ck('بدون بيانات شخصية (رقم/اسم/استعلام الرابط)', '07712345678' not in body and 'سري' not in body and '?' not in ev.get('request',{}).get('url',''), body[:300])
            await u.evaluate("for(let i=0;i<30;i++)logErr('flood '+i,'x')");await u.wait_for_timeout(600)
            ck('حد أقصى لعدد التقارير بالجلسة', len(sent)<=10, len(sent))
            ck('نفس الخطأ لا يتكرر', await u.evaluate("(()=>{const n=_SN;logErr('boom real','app.js:9');return _SN===n})()"))
            await u.evaluate("S.me={phone:'07705020400',name:'المدير',role:'admin'};document.body.insertAdjacentHTML('beforeend','<div id=tcfg>'+appCfg()+'</div>')");await u.wait_for_timeout(300)
            has=await u.evaluate("!!document.getElementById('cc7')")
            ck('حقل Sentry DSN موجود بإعدادات الإدارة', has)
            if has:
                await u.evaluate("window.alert=m=>{window.__al=m};document.getElementById('cc1').value='07701234567';document.getElementById('cc3').value='1000';document.getElementById('cc7').value='not a dsn';saveCfg()");await u.wait_for_timeout(300)
                ck('الإدارة ترفض DSN غلط', await u.evaluate("/Sentry/.test(window.__al||'')"), await u.evaluate("window.__al"))
        except Exception:
            ck('سيناريو Sentry', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
