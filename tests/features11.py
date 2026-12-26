"""Google Play build: no in-app payments (TWA referrer / ?src=play), review account card in admin"""
import os, subprocess, sys, time, traceback, asyncio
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
        await ctx.route('**/vendor/supabase.js',rsb);await ctx.route('**/cdn.jsdelivr.net/**',rsb);await ctx.route('**/fonts.g*/**',lambda r:r.abort());await ctx.route('**/unpkg.com/**',lambda r:r.abort())
        u=await ctx.new_page();u.on('pageerror',lambda e:ERR.append(str(e)))
        try:
            await u.goto(B);await u.wait_for_timeout(900)
            await u.evaluate("localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')");await u.reload();await u.wait_for_timeout(900)
            ck('أقضية ونواحي كركوك موجودة (15 بلدة بأربع أقضية)', await u.evaluate("(()=>{const t=AREAS.filter(a=>a.d!=='مدينة كركوك');return t.length===15&&['الحويجة','داقوق','الرياض','الدبس','التون كوبري','ليلان','ناحية الرشاد'].every(n=>t.some(a=>a.name===n))&&AGRP().length===5})()"))
            ck('نموذج النشر: المدينة والأقضية بقائمتين منفصلات', await u.evaluate("(()=>{let h=areaF('كركوك','القلعة');const ok1=h.includes('value=\"القلعة\" selected')&&!h.includes('الحويجة');h=areaF('كركوك','الحويجة');return ok1&&h.includes('<optgroup label=\"قضاء الحويجة\">')&&h.includes('value=\"الحويجة\" selected')&&!h.includes('القلعة')})()"))
            ck('نموذج النشر: زر «الأقضية والنواحي» يبدّل القائمة', await u.evaluate("(()=>{document.body.insertAdjacentHTML('beforeend','<div id=\"tf\">'+areaF('كركوك','القلعة')+'</div>');azForm('t');const v=[...$('ci').options].map(o=>o.value);const r=v.includes('داقوق')&&!v.includes('القلعة')&&$('ci').value==='ليلان';$('tf').remove();return r})()"))
            ck('قائمة المنطقة: تبويبين منفصلين والبحث يدوّر بالاثنين', await u.evaluate("(()=>{AZ='c';let h=shList('area','');const a=h.includes('مدينة كركوك')&&!h.includes('قضاء داقوق');AZ='t';h=shList('area','');const b=h.includes('قضاء داقوق')&&!h.includes('القلعة');AZ='c';return a&&b&&shList('area','حويجة').includes('الحويجة')&&shList('area','قلعة').includes('القلعة')})()"))
            ck('طلب السكن: تبويبين، والاختيار يبقى عند التبديل', await u.evaluate("(()=>{document.body.insertAdjacentHTML('beforeend','<div id=\"tw\">'+wAreas('كركوك',['داقوق'])+'</div>');const vis=()=>[...document.querySelectorAll('#wcs [data-z]')].filter(x=>!x.hidden).map(x=>x.dataset.z).filter((v,i,A)=>A.indexOf(v)===i).join();const a=vis()==='t';azW('c');const b=vis()==='c';const r=a&&b&&[...document.querySelectorAll('#wcs .on')].map(b=>b.dataset.a).join()==='داقوق';$('tw').remove();return r})()"))
            ck('الموقع العادي: النشر مدفوع', await u.evaluate("STORE===false&&PR()>0"))
            await u.goto(B+'?src=play');await u.wait_for_timeout(1000)
            ck('نسخة Google Play تنعرف وتنحفظ', await u.evaluate("STORE===true&&sessionStorage.getItem('ejari_src')==='play'&&!localStorage.getItem('ejari_src')"))
            u2=await ctx.new_page();await u2.goto(B);await u2.wait_for_timeout(900)
            ck('تبويب كروم جديد ما يورث علامة Play (الدفع يطلع)', await u2.evaluate("STORE===false"));await u2.close()
            await u.goto(B);await u.wait_for_timeout(900)
            ck('تبقى نسخة Play بعد إعادة الفتح', await u.evaluate("STORE===true"))
            ck('نسخة Play: النشر وطلب السكن مجانيين', await u.evaluate("PR()===0&&wPrice()===0"))
            ck('نسخة Play: ماكو أزرار ترويج أو تثبيت', await u.evaluate("(()=>{const p={id:1,ok:1,pd:0,owner:'x'};return promoBtn(p)===''})()"))
            ck('نسخة Play: طلب التثبيت ما يسوي شي', await u.evaluate("(async()=>{window.ask=async()=>{throw 'asked'};await pinReq(1);await trReq(1);return true})()"))
            ck('نسخة Play: صفحة الرصيد والترويج مقفولة', await u.evaluate("(async()=>{S.me={phone:'07700000001',name:'x',uid:100001};go('wal');const a=tab!=='wal';let n=0;window.sheetOpen=()=>{n++};boostOpen('m','1');await spPay('1','',0,'promo',{});return a&&n===0})()"))
            ck('نسخة Play: الدعوة بدون ذكر رصيد', await u.evaluate("(()=>{S.me={phone:'07700000001',name:'x',uid:100001};S.users=[S.me];return !invite().includes('رصيد')})()"))
            await u.evaluate("window.pull=async()=>0;window.pullSoon=()=>{};S.me={phone:'07705020400',name:'المدير',role:'admin'};S.users=[S.me]")
            h=await u.evaluate("rvCard()")
            ck('بطاقة حساب المراجع بالإدارة', 'rvp' in h and 'rvw' in h and 'App access' in h)
            ck('كلمة سر المراجع قوية (10 أحرف، حروف وأرقام)', await u.evaluate("[...Array(20)].every(()=>{const p=rvPw();return p.length===10&&/\\d/.test(p)&&/[a-z]/i.test(p)})"))
            await u.evaluate("window.__fn=[];fn=async(a,b)=>{__fn.push([a,b]);return {ok:true}};document.body.insertAdjacentHTML('beforeend',rvCard());$('rvp').value='07800000123';$('rvw').value='Abcd2345xy'")
            await u.evaluate("rvMake()");await u.wait_for_timeout(300)
            ck('إنشاء حساب المراجع يرسل الطلب الصحيح', await u.evaluate("__fn.some(x=>x[0]==='review-create'&&x[1].phone==='07800000123'&&x[1].pw==='Abcd2345xy')&&RVC&&RVC.phone==='07800000123'"))
        except Exception:
            traceback.print_exc();ck('exception',0)
        try:
            IOS='Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1'
            for ua,name,want in [(IOS,'Safari',['إضافة إلى الشاشة الرئيسية','iar']),(IOS.replace('Safari/604.1','Instagram 300.0'),'Instagram',['Safari','نسخ الرابط'])]:
                c2=await br.new_context(viewport={'width':390,'height':844},service_workers='block',user_agent=ua);await c2.route('**/vendor/supabase.js',rsb);await c2.route('**/cdn.jsdelivr.net/**',rsb);await c2.route('**/fonts.g*/**',lambda r:r.abort());await c2.route('**/unpkg.com/**',lambda r:r.abort())
                q=await c2.new_page();q.on('pageerror',lambda e:ERR.append(str(e)))
                await q.goto(B);await q.wait_for_timeout(700);await q.evaluate("localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')");await q.reload();await q.wait_for_timeout(11000)
                h=await q.evaluate("($('sht')||{}).innerHTML||''")
                ck(f'الآيفون ({name}): تطلع شاشة التثبيت وحدها', 'ثبّت أجرلي' in h and all(w in h for w in want), h[:200])
                await q.evaluate("closeSheet(1)");await q.reload();await q.wait_for_timeout(11000)
                ck(f'الآيفون ({name}): ما تتكرر بنفس الأسبوع', not await q.evaluate("!!$('sht')"))
                await c2.close()
        except Exception:
            traceback.print_exc();ck('exception ios',0)
        try:
            AND='Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36'
            for ua,name,want in [(AND,'Chrome',['تثبيت التطبيق','⋮']),(AND+' Instagram 300.0','Instagram',['intent://','package=com.android.chrome','r=uni'])]:
                c2=await br.new_context(viewport={'width':390,'height':844},service_workers='block',user_agent=ua);await c2.route('**/vendor/supabase.js',rsb);await c2.route('**/cdn.jsdelivr.net/**',rsb);await c2.route('**/fonts.g*/**',lambda r:r.abort());await c2.route('**/unpkg.com/**',lambda r:r.abort())
                q=await c2.new_page();q.on('pageerror',lambda e:ERR.append(str(e)))
                await q.goto(B);await q.wait_for_timeout(600);await q.evaluate("localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')")
                await q.goto(B+'?r=uni');await q.wait_for_timeout(7000)
                h=await q.evaluate("($('sht')||{}).innerHTML||''")
                ck(f'أندرويد ({name}) من باركود: تطلع شاشة التنزيل', 'نزّل' in h and all(w in h for w in want), h[:300])
                ck(f'أندرويد ({name}): مصدر الزيارة ينحفظ', await q.evaluate("localStorage.getItem('ejari_ref')==='uni'"))
                if name=='Chrome':
                    await q.evaluate("closeSheet(1);window.__p=0;DIP={prompt(){__p=1},userChoice:Promise.resolve({})};andSheet()");await q.wait_for_timeout(300)
                    await q.evaluate("[...$('sht').querySelectorAll('button')].find(b=>b.innerText.includes('نزّل التطبيق')).click()");await q.wait_for_timeout(300)
                    ck('أندرويد: زر «نزّل التطبيق» يفتح نافذة التثبيت', await q.evaluate("__p===1"))
                    await q.evaluate("closeSheet(1);S.cfg.teaser={on:1,start:new Date(Date.now()-864e5).toISOString(),end:new Date(Date.now()+864e5).toISOString()};S.me={phone:'g',guest:1,role:'guest'};DIP=null;andSheet()");await q.wait_for_timeout(300)
                    ck('بوضع نزلني: شاشة التنزيل ما بيها اسم أجرلي', 'أجرلي' not in await q.evaluate("$('sht').innerText"))
                await c2.close()
        except Exception:
            traceback.print_exc();ck('exception android',0)
        ck('لا أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
asyncio.run(main())
