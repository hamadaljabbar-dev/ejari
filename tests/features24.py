"""24h cards (WhatsApp, photos, delivery badge) and customer contact details on water/gas/oil delivery orders."""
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
        await ctx.route('**/vendor/supabase.js',rsb);await ctx.route('**/cdn.jsdelivr.net/**',rsb);await ctx.route('**/fonts.g*/**',lambda r:r.abort())
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        u=await ctx.new_page();u.on('pageerror',lambda e:ERR.append(str(e)[:200]))
        await u.goto(B);await u.wait_for_timeout(800)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await u.reload();await u.wait_for_timeout(1200)
        try:
            ev=lambda js:u.evaluate(js)
            await ev("""pull=async()=>0;window.__c=[];window.ask=()=>Promise.resolve(true);schedPush=()=>{};
              S.me={phone:'07755555555',name:'زبون',role:'user'};S.cfg={dlv:1,m24:1};
              S.dlp=[{id:'07788880002',n:'مياه الصفاء',ks:['water'],ar:['القلعة'],ok:1,on:1,h24:1,fee:500,rt:{n:0,s:0},pr:[{k:'water',n:'جالون',p:1000,u:'جالون'}]},
                     {id:'07788880001',n:'بقالة النور',ks:['groc'],ar:['القلعة'],ok:1,on:1,h24:1,fee:1000,rt:{n:0,s:0},pr:[{k:'groc',n:'حليب',p:1500,u:'علبة',img:'',ic:'milk',off:0}]}];
              S.dlo=[];sb={rpc:async(n,a)=>{__c.push([n,a]);await new Promise(r=>setTimeout(r,60));return window.__fail?{data:null,error:{message:window.__fail}}:{data:'oid1',error:null}}};0""")
            # ---- 24h card ----
            await ev("""S.m24=[{id:'m_1',n:'صيدلية الشفاء',c:'ph',ph:'07701234567',wa:'07709998877',dv:1,im:['https://media.ejari.site/a/1.webp','https://media.ejari.site/a/2.webp'],la:35.46,lo:44.39,ok:1,hd:0,u:'07700000009'},
              {id:'m_2',n:'مخبز الصباح',c:'bk',ph:'07701112233',la:35.47,lo:44.4,ok:1,hd:0,u:'07700000009'}];tab='m24';draw()""")
            ck('البطاقة: علامة يوجد توصيل بس لمن عنده', await ev("(()=>{const c=[...document.querySelectorAll('#app .m24c')];return c.length===2&&c[0].innerText.includes('يوجد توصيل')&&!c[1].innerText.includes('يوجد توصيل')})()"))
            ck('البطاقة: شريط صور بصورتين', await ev("(()=>{const c=document.querySelector('#app .m24c');return c.querySelectorAll('.m24im img').length===2&&c.querySelector('.m24im img').getAttribute('src')==='https://media.ejari.site/a/1.webp'})()"))
            ck('البطاقة: بدون صور بدون شريط', await ev("!document.querySelectorAll('#app .m24c')[1].querySelector('.m24im')"))
            ck('واتساب: رقم الواتساب إذا موجود', await ev("document.querySelectorAll('#app .m24c')[0].querySelector('a[href^=\"https://wa.me/\"]').href==='https://wa.me/9647709998877'"))
            ck('واتساب: بدون رقم واتساب يستخدم رقم الهاتف', await ev("document.querySelectorAll('#app .m24c')[1].querySelector('a[href^=\"https://wa.me/\"]').href==='https://wa.me/9647701112233'"))
            # ---- 24h form ----
            await ev("S.m24[0].u='07755555555';tab='m24r';draw();m24Edit('m_1')");await u.wait_for_timeout(200)
            ck('النموذج: حقل واتساب وخيار توصيل وصورتين محملتين', await ev("(()=>{const h=document.getElementById('app');return h.querySelector('#m24w').value==='07709998877'&&h.querySelector('#m24d').checked&&h.querySelectorAll('.m24ed img').length===2})()"))
            await ev("""(async()=>{window.media=async()=>'https://media.ejari.site/m24/new.webp';const c=document.createElement('canvas');c.width=c.height=8;const b=await new Promise(r=>c.toBlob(r,'image/png'));window.__f=new File([b],'a.png',{type:'image/png'});await m24Img({files:[window.__f],value:''});await m24Img({files:[window.__f],value:''})})()""");await u.wait_for_timeout(500)
            ck('الصور: الحد الأقصى 3 ولا تتجاوزه', await ev("M24R.im.length===3&&document.querySelectorAll('#app .m24ed img').length===3&&!document.querySelector('#app input[type=file]')"))
            await ev("m24ImDel(0)")
            ck('الصور: الحذف يشيل صورة', await ev("M24R.im.length===2&&document.querySelectorAll('#app .m24ed img').length===2"))
            await ev("document.getElementById('m24w').value='123'");await ev("m24Save()");await u.wait_for_timeout(200)
            ck('واتساب غلط: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('الواتساب')&&S.m24[0].wa==='07709998877'"))
            await ev("document.getElementById('m24w').value='07701110000';document.getElementById('m24d').checked=false");await ev("m24Save()");await u.wait_for_timeout(300)
            ck('الحفظ: الواتساب والتوصيل يتغيرون والصور تغيّرت فيرجع للمراجعة', await ev("(()=>{const p=S.m24[0];return p.wa==='07701110000'&&p.dv===0&&p.im.length===2&&p.ok===0&&p.pd===1})()"))
            await ev("Object.assign(S.m24[0],{ok:1,pd:0});m24Edit('m_1');document.getElementById('m24w').value='07702220000'");await ev("m24Save()");await u.wait_for_timeout(300)
            ck('تعديل الواتساب فقط: يبقى معتمد', await ev("S.m24[0].wa==='07702220000'&&S.m24[0].ok===1"))
            # ---- delivery contact card ----
            await ev("localStorage.removeItem('ejari_dlct');DLCT={n:'',p:'',p2:'',la:'',lo:''};DLK='water';DLA='القلعة';DLSH=1;tab='dlv';DLP=null;draw();dlvOpenP('07788880002');dlvQ(0,1);window.__c.length=0;0")
            ck('الماء: بطاقة بيانات الزبون (اسم ورقم ورقم ثاني وموقع)', await ev("(()=>{const h=document.getElementById('app');return !!h.querySelector('#dlc_n')&&!!h.querySelector('#dlc_p')&&!!h.querySelector('#dlc_p2')&&h.innerText.includes('حدد موقعي الحالي')})()"))
            ck('الاسم والرقم يتعبون من الحساب', await ev("document.getElementById('dlc_n').value==='زبون'&&document.getElementById('dlc_p').value==='07755555555'"))
            await ev("document.getElementById('dlc_n').value='';document.getElementById('dlc_n').dispatchEvent(new Event('input'))");await ev("dlvSend()");await u.wait_for_timeout(150)
            ck('بدون اسم: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('اسمك')&&!__c.some(c=>c[0]==='dlv_order')"))
            await ev("document.getElementById('dlc_n').value='سعد';document.getElementById('dlc_n').dispatchEvent(new Event('input'));document.getElementById('dlc_p').value='0770';document.getElementById('dlc_p').dispatchEvent(new Event('input'))");await ev("dlvSend()");await u.wait_for_timeout(150)
            ck('رقم غلط: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('رقمك')&&!__c.some(c=>c[0]==='dlv_order')"))
            await ev("document.getElementById('dlc_p').value='07701112222';document.getElementById('dlc_p').dispatchEvent(new Event('input'));document.getElementById('dlc_p2').value='55';document.getElementById('dlc_p2').dispatchEvent(new Event('input'))");await ev("dlvSend()");await u.wait_for_timeout(150)
            ck('رقم ثاني غلط: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('الثاني')&&!__c.some(c=>c[0]==='dlv_order')"))
            await ev("document.getElementById('dlc_p2').value='';document.getElementById('dlc_p2').dispatchEvent(new Event('input'))");await ev("dlvSend()");await u.wait_for_timeout(150)
            ck('بدون موقع: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('موقعك')&&!__c.some(c=>c[0]==='dlv_order')"))
            await ev("document.getElementById('dlc_p2').value='07709998888';document.getElementById('dlc_p2').dispatchEvent(new Event('input'))")
            await ev("navigator.geolocation.getCurrentPosition=(ok)=>ok({coords:{latitude:35.46574,longitude:44.39211}});dlvGps()");await u.wait_for_timeout(200)
            ck('الموقع: يحفظ الإحداثيات ويغيّر نص الزر', await ev("DLCT.la===35.46574&&DLCT.lo===44.39211&&document.getElementById('app').innerText.includes('تم تحديد موقعك')"))
            await ev("dlvSend()");await u.wait_for_timeout(350)
            ck('الإرسال: استدعاء واحد بالاسم والرقم والموقع الدقيق', await ev("(()=>{const c=__c.filter(x=>x[0]==='dlv_order');const a=c[0]&&c[0][1];return c.length===1&&a.p_name==='سعد'&&a.p_ph==='07701112222'&&a.p_ph2==='07709998888'&&a.p_la===35.46574&&a.p_lo===44.39211&&a.p_prov==='07788880002'})()"))
            ck('البيانات تنحفظ للمرة الجاية', await ev("JSON.parse(localStorage.getItem('ejari_dlct')).n==='سعد'&&JSON.parse(localStorage.getItem('ejari_dlct')).p==='07701112222'&&!('la' in JSON.parse(localStorage.getItem('ejari_dlct')))"))
            # grocery stays as is
            await ev("DLK='groc';DLSH=1;tab='dlv';DLP=null;DLC=[];draw();dlvOpenP('07788880001');dlvQ(0,1);window.__c.length=0;DLCID='';0")
            ck('البقالة: بدون بطاقة بيانات', await ev("!document.getElementById('dlc_n')&&!document.getElementById('dlc_p')"))
            await ev("dlvSend()");await u.wait_for_timeout(350)
            ck('البقالة: الإرسال مثل ما هو بدون اسم ورقم', await ev("(()=>{const a=(__c.find(x=>x[0]==='dlv_order')||[])[1];return !!a&&!('p_name' in a)&&!('p_ph' in a)&&a.p_prov==='07788880001'})()"))
            # ---- provider order card ----
            await ev("""S.dlo=[{id:'o9',u:'07755555555',pv:'07788880002',k:'water',it:[{n:'جالون',p:1000,q:2}],sub:2000,fee:500,tot:2500,ar:'القلعة',note:'',st:'new',ts:Date.now(),cn:'سعد',cp:'07701112222',cp2:'07709998888',gps:1,la:35.46574,lo:44.39211},
              {id:'o8',u:'07755555555',pv:'07788880002',k:'water',it:[{n:'جالون',p:1000,q:1}],sub:1000,fee:500,tot:1500,ar:'القلعة',note:'',st:'new',ts:Date.now()-5,la:35.4,lo:44.3}]""")
            ck('المزود: الطلب يعرض اسم الزبون وأرقامه وزر المسار', await ev("(()=>{const h=document.createElement('div');h.innerHTML=dlvPOrd(S.dlo[0]);const t=h.innerText||h.textContent;return t.includes('سعد')&&t.includes('07701112222')&&t.includes('07709998888')&&!!h.querySelector('a[href=\"tel:07701112222\"]')&&!!h.querySelector('a[href=\"tel:07709998888\"]')&&h.querySelector('a[href*=\"google.com/maps/dir\"]').href.includes('35.46574,44.39211')})()"))
            ck('المزود: طلب قديم بدون بيانات: يتصل برقم الحساب وبدون مسار', await ev("(()=>{const h=document.createElement('div');h.innerHTML=dlvPOrd(S.dlo[1]);return !!h.querySelector('a[href=\"tel:07755555555\"]')&&!h.querySelector('a[href*=\"google.com/maps/dir\"]')})()"))
            ck('ما في أخطاء JS', not ERR, ERR[:3])
        except Exception as ex:
            ck('تشغيل الاختبار', False, traceback.format_exc()[-600:])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
