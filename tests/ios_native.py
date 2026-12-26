"""App Store build (Capacitor): store mode, links and site calls use ejari.site, no install prompts; and user blocking."""
import os, subprocess, sys, time, traceback, asyncio
from _browser import CHROME
from playwright.async_api import async_playwright
DIST=sys.argv[1]; PORT=sys.argv[2]; B=f'http://127.0.0.1:{PORT}/'
D=os.path.dirname(os.path.abspath(__file__))
MOCK=open(D+'/../tools/mock_supabase.js',encoding='utf-8').read()+'\n'+open(D+'/mock_ext.js',encoding='utf-8').read()
UA='Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148'
CAP="window.__sh=[];window.__hp=0;window.Capacitor={isNativePlatform:()=>true,Plugins:{SplashScreen:{hide:async()=>{window.__sp=(window.__sp||0)+1;window.__spb=!!BOOT}},Share:{share:async o=>{__sh.push(o)}},Haptics:{impact:async()=>{__hp++}},PushNotifications:{addListener:(n,f)=>{(window.__pl=window.__pl||{})[n]=f},checkPermissions:async()=>({receive:window.__pp||'prompt'}),requestPermissions:async()=>({receive:window.__pp=window.__want||'granted'}),register:async()=>{__pl.registration({value:'ab'.repeat(32)})}}}};"
R=[];ERR=[]
def ck(n,ok,d=''):
    R.append(bool(ok));print(('PASS ' if ok else 'FAIL ')+n+(f' -- {d}' if d and not ok else ''),flush=True)
async def main():
    srv=subprocess.Popen(['python3','-m','http.server',PORT,'--bind','127.0.0.1'],cwd=DIST,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);time.sleep(1)
    async with async_playwright() as p:
        br=await p.chromium.launch(executable_path=CHROME,args=['--no-sandbox'])
        async def page(native):
            c=await br.new_context(viewport={'width':390,'height':844},service_workers='block',user_agent=UA)
            async def rsb(r):
                if 'supabase' in r.request.url: await r.fulfill(status=200,content_type='application/javascript',body=MOCK)
                else: await r.abort()
            await c.route('**/vendor/supabase.js',rsb);await c.route('**/cdn.jsdelivr.net/**',rsb);await c.route('**/fonts.g*/**',lambda r:r.abort());await c.route('**/unpkg.com/**',lambda r:r.abort());await c.route('https://ejari.site/**',lambda r:r.abort())
            if native: await c.add_init_script(CAP)
            u=await c.new_page();u.on('pageerror',lambda e:ERR.append(str(e)))
            await u.goto(B);await u.wait_for_timeout(700)
            await u.evaluate("localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')");await u.reload();await u.wait_for_timeout(900)
            return u
        try:
            u=await page(True)
            ck('نسخة App Store: وضع المتجر بدون دفع', await u.evaluate("NATIVE===true&&STORE===true&&PR()===0"))
            ck('الروابط والـAPI على ejari.site', await u.evaluate("SITE==='https://ejari.site'&&API===SITE"))
            ck('ماكو طلب تثبيت أو إضافة للشاشة الرئيسية', await u.evaluate("isSA()&&!canInst()&&!pushNeed()"))
            await u.wait_for_timeout(9500)
            ck('شاشة البداية تختفي بعد ما يجهز التطبيق', await u.evaluate('__sp===6&&__spb===true'))
            ck('الشريط السفلي الفارغ ما يبين', await u.evaluate("(()=>{const a=getComputedStyle($('nav')).display,h=$('nav').innerHTML;$('nav').innerHTML='';const b=getComputedStyle($('nav')).display;$('nav').innerHTML=h;return a==='flex'&&b==='none'})()"))
            ck('شاشة شرح التثبيت ما تطلع', not await u.evaluate("!!$('sht')"))
            r=await u.evaluate("(async()=>{S.me={phone:'07700000001',name:'x',uid:100001};S.users=[S.me];const b=document.createElement('div');b.innerHTML=invite();document.body.appendChild(b);await navigator.share({title:'t',text:'x',url:SITE});vib(5);return [__sh.length,__hp]})()")
            ck('المشاركة والاهتزاز أصليين', r==[1,1], r)
            ck('رابط الخصوصية يتحول لرابط الموقع', await u.evaluate("(()=>{const a=document.createElement('a');a.target='_blank';a.href='privacy.html';document.body.appendChild(a);a.addEventListener('click',e=>e.preventDefault());a.click();return a.href})()")=='https://ejari.site/privacy.html')
            t=await u.evaluate("""(async()=>{const q=tsSolve('KEY'),f=document.querySelector('iframe[title=Turnstile]');const src=f.src;
              dispatchEvent(new MessageEvent('message',{data:{tok:'bad'},origin:'https://evil.example',source:f.contentWindow}));
              dispatchEvent(new MessageEvent('message',{data:{tok:'good'},origin:'https://ejari.site',source:f.contentWindow}));
              const r=await q;return [src,r.t,!!document.querySelector('iframe[title=Turnstile]')]})()""")
            ck('فحص البشر من صفحة الموقع، ويرفض غير الموقع', t==['https://ejari.site/ts?k=KEY','good',False], t)
            r=await u.evaluate('''(async()=>{S.me={phone:'07700000001',name:'x',uid:100001};window.__rpc=[];const o=sb.rpc;sb.rpc=(n,a)=>{__rpc.push([n,a]);return Promise.resolve({data:n==='block_list'?['07700000009']:true})};
              localStorage.removeItem('ejari_apns');await pushSub(0);const a=[pushNeed(),__rpc.length,pushCard().includes('الشاشة الرئيسية')];await pushSub(1);await new Promise(r=>setTimeout(r,50));const sv=__rpc.filter(x=>x[0]==='push_save');const b=[pushNeed(),sv.length>0&&sv[0][1].p_sub.endpoint];
              await pushDrop();const c=(__rpc.find(x=>x[0]==='push_drop')||[,{}])[1].p_endpoint;await bkSync();const d=isBk('07700000009');localStorage.removeItem(bkK());localStorage.removeItem(bkK()+'_s');sb.rpc=o;return [a,b,c,d]})()''')
            EP='https://api.push.apple.com/3/device/'+'ab'*32
            ck('إشعارات الآيفون: ما تطلب إلا بضغطة المستخدم', r[0]==[True,0,False], r)
            ck('إشعارات الآيفون: التفعيل يحفظ رمز الجهاز، والخروج يمسحه', r[1]==[False,EP] and r[2]==EP, r)
            ck('قائمة الحظر ترجع من السيرفر', r[3]==True, r)
            w=await page(False)
            ck('الموقع العادي ما يتغير', await w.evaluate("NATIVE===false&&API===''&&SITE===location.origin&&STORE===false"))
            for q,n in ((u,'التطبيق'),(w,'الموقع')):
                await q.evaluate("""(()=>{window.ask=async()=>true;window.pull=async()=>0;S.me={phone:'07700000001',name:'أنا',uid:100001};S.users=[S.me,{phone:'07700000002',name:'مزعج'},{phone:'07700000003',name:'زين'}];
                  S.props=[2,3].map(i=>({id:i,ok:1,pd:0,st:'a',owner:'0770000000'+i,title:'t'+i,price:1,ts:Date.now(),gov:'كركوك',t:'house',vid:'v'}));MK.own=0;MK.l=[{id:'a',u:'07700000002'},{id:'b',u:'07700000003'}];CR.own=0;CR.l=[{id:'a',u:'07700000002'}];STL=[{id:1,u:'07700000002',ts:1}];
                  S.dm={'2|07700000001':[{f:'07700000002',t:'سب',ts:Date.now(),a:'07700000002',b:'07700000001'}],'3|07700000001':[{f:'07700000003',t:'هلا',ts:Date.now(),a:'07700000003',b:'07700000001'}]};S.nt=[{k:'m',to:S.me.phone,from:'07700000002',ts:Date.now()},{k:'s',to:S.me.phone,from:'support',ts:Date.now()}]})()""")
                b0=await q.evaluate("[flt().length,mkItems().length,crItems().length,stGroups().length,(inbox().match(/data-sk=\"d:/g)||[]).length,S.nt.filter(okN).length]")
                await q.evaluate("blkU('07700000002')");await q.wait_for_timeout(200)
                b1=await q.evaluate("[flt().length,mkItems().length,crItems().length,stGroups().length,(inbox().match(/data-sk=\"d:/g)||[]).length,S.nt.filter(okN).length]")
                ck(f'الحظر ({n}): يخفي الإعلانات والستوري والرسائل والتنبيهات', b0==[2,2,1,1,2,2] and b1==[1,1,0,0,1,1], (b0,b1))
                ck(f'الحظر ({n}): المحادثة مقفولة ومحفوظ بالجهاز فقط', await q.evaluate("(()=>{dmk='2|07700000001';const h=dm();return h.includes('محظور')&&!h.includes('id=\"mi\"')&&!JSON.stringify(S.me).includes('07700000002')})()"))
                await q.evaluate("blkSheet()");ck(f'الحظر ({n}): القائمة بالإعدادات', 'مزعج' in await q.inner_text('#sht') and 'blkSheet' in await q.evaluate("setP()"));await q.evaluate("closeSheet(1)")
                await q.evaluate("blkU('07700000002')");ck(f'الحظر ({n}): فك الحظر يرجّع كل شي', await q.evaluate("flt().length===2&&mkItems().length===2&&!isBk('07700000002')"))
            ck('الزائر والحساب نفسه: ماكو زر حظر', await w.evaluate("blkB(S.me.phone)===''&&(()=>{const m=S.me;S.me={guest:1};const r=blkB('07700000002');S.me=m;return r===''})()"))
        except Exception:
            traceback.print_exc();ck('exception',0)
        ck('بدون أخطاء بالصفحة',not ERR,ERR[:3])
        await br.close()
    srv.terminate();print('TOTAL',len(R),'PASS',sum(R))
asyncio.run(main())
