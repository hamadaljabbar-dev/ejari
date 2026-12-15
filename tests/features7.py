"""v3.9.63: publisher badge, water/electricity, deed type, electronic contracts"""
import os, subprocess, sys, time, traceback, asyncio, shutil
from _browser import CHROME
from playwright.async_api import async_playwright
DIST=sys.argv[1]; PORT=sys.argv[2]; B=f'http://127.0.0.1:{PORT}/'
D=os.path.dirname(os.path.abspath(__file__))
MOCK=open(D+'/../tools/mock_supabase.js',encoding='utf-8').read()+'\n'+open(D+'/mock_ext.js',encoding='utf-8').read()
PDFLIB=open(os.environ.get('PDFLIB_PATH','/tmp/ac/node_modules/pdf-lib/dist/pdf-lib.min.js'),encoding='utf-8').read()
R=[];ERR=[]
def ck(n,ok,d=''):
    R.append(bool(ok));print(('PASS ' if ok else 'FAIL ')+n+(f' -- {d}' if d and not ok else ''),flush=True)
# a tiny 1-page pdf
from pypdf import PdfWriter
w=PdfWriter();w.add_blank_page(width=595,height=842);w.write(os.path.join(DIST,'t.pdf'))
async def main():
    srv=subprocess.Popen(['python3','-m','http.server',PORT,'--bind','127.0.0.1'],cwd=DIST,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);time.sleep(1)
    async with async_playwright() as p:
        br=await p.chromium.launch(executable_path=CHROME,args=['--no-sandbox'])
        ctx=await br.new_context(viewport={'width':390,'height':844},service_workers='block',accept_downloads=True)
        async def rsb(r):
            u=r.request.url
            if 'pdf-lib' in u: await r.fulfill(status=200,content_type='application/javascript',body=PDFLIB)
            elif 'supabase' in u: await r.fulfill(status=200,content_type='application/javascript',body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb);await ctx.route('**/fonts.g*/**',lambda r:r.abort());await ctx.route('**/unpkg.com/**',lambda r:r.abort())
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        u=await ctx.new_page();u.on('pageerror',lambda e:ERR.append(str(e)))
        await u.goto(B);await u.wait_for_timeout(900)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await u.reload();await u.wait_for_timeout(1000)
        W=lambda ms=500:u.wait_for_timeout(ms)
        try:
            # ---- listing form
            await u.evaluate("S.me={phone:'07799999999',role:'user',name:'مالك'};window.alert=m=>{window.__al=m};tab='add';detail=null;draw()");await W(600)
            ck('حقل نوع الناشر موجود', await u.evaluate("!!$('pt')&&$('pt').options.length==4"))
            ck('للإيجار: الماء والكهرباء ظاهرة والسند مخفي', await u.evaluate("$('rentx').style.display=='block'&&$('salex').style.display=='none'"))
            await u.evaluate("$('pp').value='sale';ppx()")
            ck('للبيع: السند ظاهر والماء مخفي', await u.evaluate("$('salex').style.display=='block'&&$('rentx').style.display=='none'"))
            await u.evaluate("$('ti').value='بيت للبيع';$('pr').value='100000';$('pn').value='07711111111';$('sd').value='z';window.__al=''")
            ck('ما ينشر بدون اختيار الصفة', await u.evaluate("rd0()===null&&document.querySelector('.tst')&&document.querySelector('.tst').textContent.includes('مالك')&&document.getElementById('ptk').classList.contains('bad')"))
            await u.evaluate("$('pt').value='b'")
            ck('rd0 يحفظ الحقول (بيع)', await u.evaluate("(()=>{const p=rd0();return p&&p.pt==='b'&&p.sd==='z'&&p.wa===''&&p.el===''})()"))
            await u.evaluate("$('pp').value='rent';ppx();$('wa').value='t';$('el').value='o'")
            ck('rd0 يحفظ الحقول (إيجار)', await u.evaluate("(()=>{const p=rd0();return p&&p.pt==='b'&&p.wa==='t'&&p.el==='o'&&p.sd===''})()"))
            # ---- card/detail/filter
            await u.evaluate("""(()=>{const mk=(id,pt,x)=>Object.assign({id,t:'house',st:'a',title:'عقار '+id,gov:'كركوك',city:'عرفة',price:400000,size:200,phone:'07700000001',owner:'07700000001',ok:1,pd:0,rj:0,ts:Date.now(),pt,pp:'rent',wa:'o',el:'t'},x||{});
              S.props=[mk(1,'o'),mk(2,'f'),mk(3,'b',{pp:'sale',sd:'m',wa:'',el:''}),mk(4,'')];S.me={guest:1};tab='home';detail=null;F.pt='';draw()})()""");await W(700)
            t=await u.evaluate("document.querySelector('#list').textContent")
            await u.evaluate("F.pp='sale';draw()");await W(400)
            t+=await u.evaluate("document.querySelector('#list').textContent")
            await u.evaluate("F.pp='rent';draw()");await W(400)
            ck('شارات المالك/المكتب/الدلال على البطاقات', 'مالك' in t and 'مكتب عقاري' in t and 'دلال' in t, t[:200])
            await u.evaluate("fOpen()");await W(500);await u.evaluate("fSet('pt','o')");await W(300);await u.evaluate("closeSheet()");await W(300)
            ck('فلتر مالك فقط', await u.evaluate("document.querySelectorAll('#list .card').length==1&&document.querySelector('#list').textContent.includes('عقار 1')"))
            await u.evaluate("fSet('pt','')");await W(300)
            await u.evaluate("fOpen()");await W(400);await u.evaluate("fSet('t','sale')");await W(300)
            ck('فلتر البيع: خيار السند يظهر والماء يختفي', await u.evaluate("(()=>{const x=$('shl').innerText;return x.includes('نوع السند')&&!x.includes('الماء')})()"))
            await u.evaluate("fSet('t','rent')");await W(300)
            ck('فلتر الإيجار: الماء والكهرباء يظهرون', await u.evaluate("(()=>{const x=$('shl').innerText;return x.includes('الماء')&&x.includes('الكهرباء')&&!x.includes('نوع السند')})()"))
            await u.evaluate("fSet('t','');closeSheet()");await W(300)
            ck('رجوع للكل', await u.evaluate("document.querySelectorAll('#list .card').length==3"))
            await u.evaluate("detail=1;draw()");await W(400)
            dt=await u.evaluate("document.querySelector('.dig').textContent.replace(/\\s+/g,' ')")
            ck('تفاصيل الإيجار: ماء على المؤجر وكهرباء على المستأجر', 'فاتورة الماءعلى المؤجر' in dt and 'فاتورة الكهرباءعلى المستأجر' in dt, dt)
            await u.evaluate("detail=3;draw()");await W(400)
            ck('تفاصيل البيع: نوع السند الطابو الصرف', 'الطابو الصرف' in await u.evaluate("document.querySelector('.dig').textContent"))
        except Exception:
            ck('سيناريو',False,traceback.format_exc()[-600:])
        ck('لا أخطاء JS',not ERR,str(ERR))
        await br.close()
    srv.terminate();os.remove(os.path.join(DIST,'t.pdf'));print(f"{sum(R)}/{len(R)}")
asyncio.run(main())
