"""Commute lines board: pure helpers, data registration, board, publish and request screens, admin review."""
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
            await ev("window.fillv2=()=>{const a=document.getElementById('ln_ph');if(a)a.value='07701112233';const l=document.getElementById('la');if(l){l.value='35.46';document.getElementById('lo').value='44.39'}};0")
            # --- Task 3: pure helpers and registration ---
            await ev("S.cfg={};S.me={phone:'07700000001',role:'user'};0")
            ck('lnOn: دائماً مفعّل', await ev("lnOn()===true"))
            await ev("S.cfg.lines=1;0")
            ck('okRow: منشور خط بوجهة عربية يقبل (ln_posts)', await ev("okRow({id:'l_x1',data:{k:'s',fa:'رحيم آوا',to:'واسطي',ph:'07701112233',la:35.4,lo:44.3}},'ln_posts')===true"))
            ck('okRow: بقية الجداول لسا تمنع to غير آمن', await ev("okRow({id:'n_1',data:{to:'<b>x</b>'}},'notifs')===false"))
            ck('lnOn: يظهر لما المفتاح شغال', await ev("lnOn()===true"))
            await ev("S.cfg={};S.me={phone:'07700000002',role:'admin'};0")
            ck('lnOn: الأدمن يشوفه دائماً', await ev("lnOn()===true"))
            ck('lnLive: معتمد وغير منتهٍ فقط', await ev("lnLive({ok:1,ex:Date.now()+1e6})&&!lnLive({ok:0,ex:Date.now()+1e6})&&!lnLive({ok:1,ex:Date.now()-1})&&!lnLive({ok:1})"))
            ck('lnDays: أحد-خميس', await ev("lnDays([0,1,2,3,4])==='من الأحد إلى الخميس'"))
            ck('lnDays: السبت-الخميس', await ev("lnDays([6,0,1,2,3,4])==='من السبت إلى الخميس'"))
            ck('lnDays: أيام متفرقة', await ev("lnDays([2,0])==='الأحد / الثلاثاء'"))
            ck('lnDays: كل يوم', await ev("lnDays([0,1,2,3,4,5,6])==='كل يوم'"))
            await ev("""window.PL=[{id:'a',k:'d',ok:1,ex:Date.now()+1e6,fa:'الرشاد',to:'نفط الشمال',ts:1},
              {id:'b',k:'s',ok:1,ex:Date.now()+1e6,fa:'القلعة',to:'التربية',ts:3},
              {id:'c',k:'d',ok:1,ex:Date.now()-1,fa:'الرشاد',to:'نفط الشمال',ts:9},
              {id:'d',k:'d',ok:0,ex:Date.now()+1e6,fa:'الرشاد',to:'نفط الشمال',ts:9},
              {id:'e',k:'d',ok:1,ex:Date.now()+1e6,fa:'عرفة',to:'الرشاد',ts:2}];0""")
            ck('lnRank: يستبعد المنتهي وغير المعتمد', await ev("lnRank(PL,{}).map(p=>p.id).join()==='b,e,a'"))
            ck('lnRank: فلتر النوع', await ev("lnRank(PL,{k:'d'}).map(p=>p.id).join()==='e,a'"))
            ck('lnRank: فلتر المنطقة (من أو لوين)', await ev("lnRank(PL,{k:'d',area:'الرشاد'}).map(p=>p.id).join()==='e,a'&&lnRank(PL,{area:'القلعة'}).map(p=>p.id).join()==='b'"))
            ck('lnRank: لا يغيّر الأصل', await ev("PL.map(p=>p.id).join()==='a,b,c,d,e'"))
            ck('تسجيل الجدول: RO وAP بدون WR وبدون PUB/PRIV', await ev("typeof RO.ln_posts==='function'&&typeof AP.ln_posts==='function'&&WR.ln_posts===undefined&&!PUB.includes('ln_posts')&&!PRIV.includes('ln_posts')"))
            ck('AP/RO: يرجّعون نفس الصفوف', await ev("(()=>{AP.ln_posts([{id:'l_1',data:{fa:'ص'}}]);const r=RO.ln_posts();return r.length===1&&r[0].id==='l_1'&&r[0].data.fa==='ص'&&S.ln[0].id==='l_1'})()"))
            ck('تسجيل الخروج يفرّغ بيانات الخطوط', await ev("(()=>{S.lnm=[1];S.lnr=[1];S.lna=[1];clearSession();return S.ln.length===0&&S.lnm.length===0&&S.lnr.length===0&&S.lna.length===0})()"))
            # --- Task 4: board and contact request ---
            await ev("""pull=async()=>0;window.__c=[];window.__ask=0;window.ask=()=>Promise.resolve(true);
              S.me={phone:'07755555555',name:'زبون',role:'user'};S.cfg={lines:1};LNK='d';LNA='';S.lnp={};
              const F=Date.now()+1e7;
              S.ln=[{id:'l_d1',k:'d',fa:'الرشاد',to:'شركة نفط الشمال',hf:'07:00',ht:'15:00',dy:[0,1,2,3,4],st:3,pr:50000,ph:'07700000099',sh:1,ok:1,ex:F,ts:5},
                    {id:'l_d2',k:'d',fa:'عرفة',to:'مديرية التربية',hf:'07:30',ht:'',dy:[0,1,2,3,4],st:2,pr:0,ph:'07700000088',sh:1,ok:1,ex:F,ts:4},
                    {id:'l_dx',k:'d',fa:'المنتهي',to:'مكان قديم',hf:'07:30',ht:'',dy:[0],st:2,pr:0,ph:'07700000077',sh:1,ok:1,ex:1,ts:9},
                    {id:'l_s1',k:'s',fa:'القلعة',to:'مصرف الرافدين',hf:'08:00',ht:'',dy:[0,1,2,3,4],st:0,pr:0,ph:'',sh:0,ok:1,ex:F,ts:6},
                    {id:'l_s2',k:'s',fa:'الواسطي',to:'جامعة كركوك',hf:'08:00',ht:'',dy:[0,1,2,3,4],st:0,pr:0,ph:'',sh:1,ok:1,ex:F,ts:3},
                    {id:'l_s3',k:'s',fa:'تسعين',to:'مستشفى آزادي',hf:'08:00',ht:'',dy:[0,1,2,3,4],st:0,pr:0,ph:'',sh:0,ok:1,ex:F,ts:2}];
              S.lnr=[{id:'q_1',post:'l_s3',dpost:'l_d1',st:'y',ts:1,role:'out',d:S.ln[5]}];window.__inb0=S.lnr.slice();
              sb={rpc:async(n,a)=>{__c.push([n,a]);await new Promise(r=>setTimeout(r,60));if(window.__fail)return {data:null,error:{message:window.__fail}};return {data:n==='ln_phone'?'07766667777':(n==='ln_ask'?'q_new':(n==='ln_inbox'?window.__inb0:null)),error:null}}};0""")
            ck('lnEntry: يظهر حتى بدون مفتاح', await ev("(()=>{S.cfg={};const a=lnEntry();S.cfg={lines:1};return a.includes('خطوط')&&a.includes(\"go('ln')\")})()"))
            ck('خطوط/دردشة: زر راسل على إعلان كابتن، ومخفي على إعلاني وعلى طلب راكب لغير الكابتن', await ev("(()=>{const sv=S.lnm;S.lnm=[{id:'my1',k:'s',ok:1}];const a=lnChatB({id:'d9',k:'d',fa:'كركوك',to:'أربيل'}).includes('lnChatOpen'),b=lnChatB({id:'my1',k:'s'})==='',c=lnChatB({id:'s9',k:'s'})==='';S.lnm=[{id:'dd',k:'d',ok:1}];const d=lnChatB({id:'s9',k:'s'}).includes('lnChatOpen');S.lnm=sv;return a&&b&&c&&d})()"))
            ck('خطوط/دردشة: الإرسال يمر بالسيرفر بدون رقم ويطلع بالشاشة', await ev("(async()=>{const o=sb.rpc,C=[];sb.rpc=async(f,a)=>{C.push([f,a]);return f==='ln_chat_send'?{data:'th1',error:null}:{data:[],error:null}};lnChatOpen('d9','كركوك ← أربيل');await new Promise(r=>setTimeout(r,50));document.getElementById('lnci').value='بيه مكان؟';await lnChatSend();const h=document.getElementById('app').innerHTML;sb.rpc=o;const s=C.find(c=>c[0]==='ln_chat_send');return tab==='lnch'&&s&&s[1].p_post==='d9'&&s[1].p_t==='بيه مكان؟'&&!JSON.stringify(s[1]).match(/07\\d{9}/)&&h.includes('بيه مكان؟')&&LNCT.th==='th1'})()"))
            ck('خطوط/دردشة: الرسائل تطلع بقسم رسائل الخطوط والرجوع للرسائل', await ev("(()=>{LNTH=[{th:'th1',post:'d9',mine:false,t:'هلا',ts:Date.now(),fa:'كركوك',to:'أربيل'}];tab='inbox';draw();const h=document.getElementById('app').innerHTML,a=h.includes('رسائل الخطوط')&&h.includes(\"lnChatTh('th1'\");tab='lnch';back();const b=tab==='inbox';LNTH=null;return a&&b})()"))
            ck('خطوط/دردشة: إشعار lnc يفتح الرسائل', await ev("NEWK.lnc({t:'كركوك ← أربيل'})[2]==='inbox'"))
            ck('واتساب: زر لرقم موبايل فقط', await ev("waB('07712345678').includes('wa.me/9647712345678')&&waB('123')===''&&waB('07712345678','w s').includes('w s')"))
            ck('واتساب: إعلان الكابتن فيه اتصال وواتساب', await ev("lnAct({k:'d',ph:'07712345678'}).includes('wa.me/9647712345678')"))
            ck('راسل: زر يظهر لغيري ويختفي لصاحبه ولرقم غلط', await ev("(()=>{const me=S.me.phone;return xBtn('d','07711111111','مياه','07711111111').includes(\"xChat('d'\")&&xBtn('j','j1','وظيفة',me)===''&&xBtn('h','h1','مكان','123')===''})()"))
            ck('راسل: تفتح دردشة بعنوان القسم وتطلع بالرسائل تحت قسمها', await ev("(()=>{const sv=[tab,dmk];xChat('d','07711111111','مياه الصفاء','07711111111');const k=dmk,c=dmCtx(k),ok1=tab==='dm'&&/^\\d+\\|\\d{11}$/.test(k)&&c&&c.title.startsWith('🛵')&&c.A==='07711111111';S.dm[k]=[{f:S.me.phone,t:'هلا',ts:Date.now(),k,a:'07711111111',b:S.me.phone,it:DMI[k]}];tab='inbox';draw();const h=document.getElementById('app').innerHTML;delete S.dm[k];[tab,dmk]=sv;return ok1&&h.includes('رسائل التوصيل')||(ok1&&Object.keys(S.dm).length===0&&h.includes('مياه الصفاء'))})()"))
            ck('منزلي: بلاطة الخطوط تفتح القسم، وبطاقة منزلي تظهر بدون مفاتيح', await ev("(()=>{tab='hm';draw();const a=document.getElementById('app').innerHTML.includes(\"hmGo('ln')\");hmGo('ln');const c=S.cfg;S.cfg={};S.me.role='user';const b=hmEntry()!=='';S.cfg=c;return a&&tab==='ln'&&b})()"))
            ck('منزلي: بلاطة بشبكة خدمات اجرلي بالرئيسية تفتح الصفحة، وتظهر بدون مفاتيح', await ev("(()=>{const c=S.cfg;S.cfg=Object.assign({},c,{lines:1,dlv:0,m24:0});tab='home';draw();const q=()=>[...document.querySelectorAll('.hxsv .hxv button')].filter(b=>(b.getAttribute('onclick')||'').includes(\"go('hm')\"));const a=q().length===1;S.cfg=Object.assign({},c,{lines:0,dlv:0,m24:0});if(S.me)S.me.role='user';draw();const b=q().length===1;S.cfg=c;return a&&b})()"))
            ck('الإشعارات الجديدة: مراجعة الخط/التوصيل/24 ساعة/الفني، إخفاء الوظيفة، والتقييم', await ev("(()=>{const a=NEWK.lnr({t:'y'}),b=NEWK.lnr({t:'صور غير واضحة'}),c=NEWK.dpr({t:'n'}),d=NEWK.m2r({t:'y'}),f=NEWK.jh({t:'محاسب'}),g=NEWK.rt({t:'4★ · بيت'});return a[2]==='lnm'&&a[0].includes('وافقنا')&&b[1]==='صور غير واضحة'&&b[0].includes('انرفض')&&c[2]==='dlvp'&&c[1].includes('عدّله')&&d[2]==='m24r'&&f[2]==='jobs'&&f[1]==='محاسب'&&g[2]==='mine'&&!!NEWK.tkr})()"))
            await ev("tab='ln';draw()")
            ck('تبويب الكابتن: المعتمد الحي فقط', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('نفط الشمال')&&t.includes('مديرية التربية')&&!t.includes('مكان قديم')&&!t.includes('مصرف الرافدين')})()"))
            ck('بطاقة الكابتن: اتصال بالرقم، مقاعد، سعر شهري', await ev("(()=>{const t=document.getElementById('app').innerText;return !!document.querySelector('#app a[href=\"tel:07700000099\"]')&&t.includes('3')&&t.includes('من الأحد إلى الخميس')})()"))
            ck('بطاقة الكابتن: سطر لكل معلومة بدون أسهم وساعة بالعربي', await ev("(()=>{const c=document.querySelector('#app .lnc').innerText;return c.includes('من:')&&c.includes('إلى:')&&c.includes('الساعة')&&c.includes('7 الصبح')&&!c.includes('←')&&!c.includes('07:00')})()"))
            ck('زر نشر الطلب يظهر بتبويب الكابتن', await ev("document.getElementById('app').innerHTML.includes(\"lnNew('s')\")"))
            await ev("lnTab('')")
            ck('أول شاشة بدون زرّين اختيار: القائمة مباشرة', await ev("(()=>{lnTab('d');const t=document.getElementById('app').innerText;return !t.includes('شنو تريد')&&!!document.getElementById('lna')})()"))
            await ev("lnTab('s')")
            ck('كرت الباحث: زر أريد أتواصل ويّاه مع سطر شرح', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('أريد أتواصل ويّاه')&&t.includes('راح يوصله تنبيه')&&!t.includes('اطلب الرقم')})()"))
            ck('تبويب الباحثين: زر نشر خط الكابتن', await ev("document.getElementById('app').innerHTML.includes(\"lnNew('d')\")"))
            await ev("lnTab('d')")
            await ev("lnTab('s')")
            ck('تبويب الباحثين: يعرض الباحثين فقط', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('مصرف الرافدين')&&t.includes('جامعة كركوك')&&!t.includes('نفط الشمال')})()"))
            ck('رقم الباحث المخفي غير موجود بالصفحة', await ev("!document.getElementById('app').innerHTML.includes('0775555')&&!/tel:07/.test(document.getElementById('app').innerHTML)"))
            ck('أزرار الباحث: اطلب الرقم، اظهر الرقم، اظهر الرقم بعد الموافقة', await ev("(()=>{const h=document.getElementById('app').innerHTML;return h.includes(\"lnAsk('l_s1')\")&&h.includes(\"lnPhone('l_s2')\")&&h.includes(\"lnPhone('l_s3')\")&&!h.includes(\"lnAsk('l_s3')\")})()"))
            await ev("lnArea('القلعة')")
            ck('فلتر المنطقة', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('مصرف الرافدين')&&!t.includes('جامعة كركوك')})()"))
            await ev("lnArea('');window.__c.length=0;lnPhone('l_s2')");await u.wait_for_timeout(300)
            ck('اظهر الرقم: يستدعي ln_phone ويعرض tel', await ev("__c.some(c=>c[0]==='ln_phone'&&c[1].p_post==='l_s2')&&!!document.querySelector('#app a[href=\"tel:07766667777\"]')"))
            await ev("window.__c.length=0;window.__sends=Promise.all([lnAsk('l_s1'),lnAsk('l_s1')]);0");await u.wait_for_timeout(450)
            ck('اطلب الرقم: استدعاء واحد (ضغطة مزدوجة) بالمعاملات', await ev("__c.filter(c=>c[0]==='ln_ask').length===1&&JSON.stringify(__c.find(c=>c[0]==='ln_ask')[1])===JSON.stringify({p_post:'l_s1'})"))
            await ev("window.__c.length=0;window.ask=()=>Promise.resolve(false);lnAsk('l_s1')");await u.wait_for_timeout(200)
            ck('رفض التأكيد: ما يُرسل طلب', await ev("!__c.some(c=>c[0]==='ln_ask')"))
            await ev("window.ask=()=>Promise.resolve(true);window.__fail='not_driver';lnAsk('l_s1')");await u.wait_for_timeout(300)
            ck('خطأ not_driver: رسالة عربية', await ev("(document.querySelector('.tst')||{}).textContent.includes('كابتن')"))
            await ev("window.__fail=0;S.me={guest:1,phone:'g1',name:'زائر'};window.__ask=0;window.ask=(m)=>{__ask++;return Promise.resolve(false)};window.__c.length=0;lnAsk('l_s1')");await u.wait_for_timeout(200)
            ck('الزائر: طلب الرقم يفتح شاشة الدخول', await ev("__ask>=1&&!__c.some(c=>c[0]==='ln_ask')"))
            await ev("S.cfg={};S.me={phone:'07755555555',role:'user'};tab='ln';draw()")
            ck('بدون مفتاح: القسم يفتح', await ev("!document.getElementById('app').innerText.includes('القسم غير متوفر')"))
            # --- Task 5: publish, my posts, incoming requests ---
            await ev("""window.__c=[];window.__fail=0;window.ask=()=>Promise.resolve(true);const F=Date.now()+1e7;
              S.me={phone:'07711111111',name:'كابتن',role:'user'};S.cfg={lines:1};
              window.__mine=[{id:'l_m1',k:'d',fa:'الرشاد',to:'نفط الشمال',hf:'07:00',ht:'15:00',dy:[0,1,2,3,4],st:3,pr:50000,ph:'07711111111',sh:1,ok:1,pd:0,rj:0,rr:'',ex:F,ts:5},
                 {id:'l_m2',k:'d',fa:'عرفة',to:'التربية',hf:'07:30',ht:'',dy:[0,2],st:2,pr:0,ph:'07711111111',sh:1,ok:0,pd:1,rj:0,rr:'',ex:F,ts:4},
                 {id:'l_m3',k:'s',fa:'القلعة',to:'المصرف',hf:'08:00',ht:'',dy:[0,1,2,3,4],st:0,pr:0,ph:'07711111111',sh:0,ok:0,pd:0,rj:1,rr:'الوقت غير واضح',ex:F,ts:3},
                 {id:'l_m4',k:'s',fa:'تسعين',to:'المستشفى',hf:'08:00',ht:'',dy:[0,1,2,3,4],st:0,pr:0,ph:'07711111111',sh:0,ok:1,pd:0,rj:0,rr:'',ex:1,ts:2}];
              window.__inb=[{id:'q_1',post:'l_m4',dpost:'l_x',st:'w',ts:9,role:'in',d:{id:'l_x',k:'d',fa:'الرشاد',to:'نفط الشمال',hf:'07:00',ht:'',dy:[0,1,2,3,4],st:3,pr:0,ph:'07700000055',ok:1,ex:F,ts:1}}];
              S.lnm=__mine.slice();S.lnr=__inb.slice();S.ln=[];S.lnp={};
              sb={rpc:async(n,a)=>{__c.push([n,a]);await new Promise(r=>setTimeout(r,60));if(window.__fail)return {data:null,error:{message:window.__fail}};return {data:n==='ln_mine'?window.__mine:n==='ln_inbox'?window.__inb:(n==='ln_save'?a.p.id:null),error:null}}};tab='set';draw();0""")
            ck('الإعدادات: صف خطوطي', await ev("document.getElementById('app').innerText.includes('خطوطي')"))
            await ev("tab='lnm';draw()")
            ck('خطوطي: الحالات الأربع', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('منشور وظاهر')&&t.includes('تم إيقافه من الإدارة')&&t.includes('الوقت غير واضح')&&t.includes('منتهي')})()"))
            ck('طلبات الأرقام: بطاقة الكابتن وزرا أوافق وارفض', await ev("(()=>{const h=document.getElementById('app').innerHTML;return h.includes('07700000055')&&h.includes(\"lnAnswer('q_1',true)\")&&h.includes(\"lnAnswer('q_1',false)\")})()"))
            await ev("__c.length=0;lnAnswer('q_1',true)");await u.wait_for_timeout(300)
            ck('أوافق: يستدعي ln_answer بالمعاملات', await ev("(()=>{const c=__c.find(x=>x[0]==='ln_answer');return !!c&&JSON.stringify(c[1])===JSON.stringify({p_req:'q_1',p_yes:true})})()"))
            await ev("__c.length=0;lnAnswer('q_1',false)");await u.wait_for_timeout(300)
            ck('ارفض: يستدعي ln_answer بـfalse', await ev("(()=>{const c=__c.find(x=>x[0]==='ln_answer');return !!c&&c[1].p_yes===false})()"))
            await ev("__c.length=0;lnRenew('l_m4')");await u.wait_for_timeout(300)
            ck('تجديد: يستدعي ln_renew', await ev("(()=>{const c=__c.find(x=>x[0]==='ln_renew');return !!c&&c[1].p_id==='l_m4'})()"))
            await ev("__c.length=0;window.ask=()=>Promise.resolve(false);lnDel('l_m2')");await u.wait_for_timeout(200)
            ck('حذف مرفوض بالتأكيد: ما يُرسل', await ev("!__c.some(c=>c[0]==='ln_del')"))
            await ev("window.ask=()=>Promise.resolve(true);lnDel('l_m2')");await u.wait_for_timeout(300)
            ck('حذف: يستدعي ln_del', await ev("(()=>{const c=__c.find(x=>x[0]==='ln_del');return !!c&&c[1].p_id==='l_m2'})()"))
            await ev("lnNew('s')")
            ck('نموذج الباحث: معرّف l_، الرقم مخفي افتراضياً، وحقوله موجودة', await ev("/^l_[a-z0-9]{6,}$/.test(LNR.id)&&LNR.sh===0&&!!document.getElementById('ln_to')&&!!document.getElementById('ln_hf')&&document.getElementById('ln_sh')&&!document.getElementById('ln_sh').checked&&!document.getElementById('ln_st')"))
            ck('الساعة: قائمة بأوقات واضحة بدل حقل وقت', await ev("(()=>{const h=document.getElementById('ln_hf');return h.tagName==='SELECT'&&[...h.options].some(o=>o.value==='07:00'&&o.text.includes('7'))&&[...h.options].some(o=>o.value==='08:30')})()"))
            ck('الأيام: ثلاثة أزرار جاهزة وبدون أزرار الأيام المفردة', await ev("(()=>{const h=document.getElementById('app').innerHTML;return h.includes(\"lnPreset('w')\")&&h.includes(\"lnPreset('a')\")&&h.includes(\"lnPreset('c')\")&&!h.includes('lnDay(')})()"))
            await ev("lnPreset('a')")
            ck('كل الأيام: يملأ 7 أيام', await ev("LNR.dy.length===7&&!document.getElementById('app').innerHTML.includes('lnDay(')"))
            await ev("lnPreset('w')")
            ck('من الأحد للخميس: 5 أيام', await ev("JSON.stringify(LNR.dy)==='[0,1,2,3,4]'"))
            await ev("lnPreset('c')")
            ck('اختار أنا: تظهر أزرار الأيام', await ev("document.getElementById('app').innerHTML.includes('lnDay(')"))
            await ev("lnPreset('w')")
            ck('الباحث: لا مقاعد ولا سعر ولا إضافات للكابتن', await ev("!document.getElementById('ln_st')&&!document.getElementById('ln_pr')"))
            await ev("lnNew('d')")
            ck('نموذج الكابتن: مقاعد وسعر، وتنبيه ظهور الرقم', await ev("!!document.getElementById('ln_st')&&!!document.getElementById('ln_pr')&&document.getElementById('app').innerText.includes('الرقم اللي كتبته')&&!document.getElementById('ln_sh')"))
            ck('الكابتن: أزرار مقاعد 1-8 والسعر والعودة تحت إضافات', await ev("(()=>{const h=document.getElementById('app').innerHTML;const d=document.querySelector('#app details');return h.includes('lnSeat(8)')&&h.includes('lnSeat(1)')&&!!d&&d.innerText.includes('إضافات')&&d.contains(document.getElementById('ln_pr'))&&d.contains(document.getElementById('ln_ht'))})()"))
            await ev("lnSeat(5)")
            ck('زر المقاعد: يحدّث القيمة', await ev("document.getElementById('ln_st').value==='5'&&LNR.st==5"))
            await ev("lnSeat(3)")
            await ev("document.getElementById('ln_fa').value='الرشاد';document.getElementById('ln_to').value='';lnSave()")
            ck('بدون وجهة: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('لوين')&&!__c.some(c=>c[0]==='ln_save')"))
            await ev("document.getElementById('ln_to').value='نفط الشمال';LNR.dy=[];lnSave()")
            ck('بدون أيام: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('يوم')&&!__c.some(c=>c[0]==='ln_save')"))
            await ev("LNR.dy=[0,1];document.getElementById('ln_st').value='9';fillv2();lnSave()")
            ck('مقاعد خارج 1-8: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('مقاعد')&&!__c.some(c=>c[0]==='ln_save')"))
            await ev("__c.length=0;document.getElementById('ln_st').value='3';document.getElementById('ln_pr').value='40000';fillv2();window.__sends=Promise.all([lnSave(),lnSave()]);0");await u.wait_for_timeout(500)
            ck('إرسال صحيح: استدعاء واحد (ضغطة مزدوجة) بالمعاملات', await ev("(()=>{const c=__c.filter(x=>x[0]==='ln_save');const p=c[0]&&c[0][1].p;return c.length===1&&/^l_/.test(p.id)&&p.k==='d'&&p.fa==='الرشاد'&&p.to==='نفط الشمال'&&JSON.stringify(p.dy)==='[0,1]'&&p.st===3&&p.pr===40000&&p.hf==='07:00'})()"))
            ck('بعد الإرسال: يرجع لصفحة الخطوط', await ev("tab==='ln'"))
            await ev("lnNew('s');document.getElementById('ln_to').value='مصرف';document.getElementById('ln_fa').value='القلعة';__c.length=0;window.__fail='limit';fillv2();lnSave()");await u.wait_for_timeout(300)
            ck('خطأ limit: رسالة عربية', await ev("(document.querySelector('.tst')||{}).textContent.includes('3')&&tab==='lnp'"))
            await ev("window.__fail=0;lnEdit('l_m1')")
            ck('تعديل: يحمّل قيم الإعلان', await ev("LNR.id==='l_m1'&&document.getElementById('ln_to').value==='نفط الشمال'&&document.getElementById('ln_st').value==='3'"))
            await ev("S.me={guest:1,phone:'g1',name:'زائر'};window.__ask=0;window.ask=(m)=>{__ask++;return Promise.resolve(false)};tab='lnm';LNR=null;lnNew('d')");await u.wait_for_timeout(200)
            ck('الزائر: النشر يفتح شاشة الدخول', await ev("__ask>=1&&tab!=='lnp'"))
            # --- Task 6: admin review and switch ---
            await ev("""window.__c=[];window.__fail=0;window.__saves=0;schedPush=()=>{window.__saves++};const F=Date.now()+1e7;
              S.me={phone:'07700000002',name:'مدير',role:'admin'};S.cfg={};SVV='l';
              S.lna=[{id:'l_a1',k:'d',fa:'الرشاد',to:'نفط الشمال',hf:'07:00',ht:'',dy:[0,1,2,3,4],st:3,pr:0,ph:'07711111111',u:'07711111111',sh:1,ok:0,pd:1,rj:0,rr:'',ex:F,ts:5},
                     {id:'l_a2',k:'s',fa:'القلعة',to:'المصرف',hf:'08:00',ht:'',dy:[0,1,2,3,4],st:0,pr:0,ph:'07722222222',u:'07722222222',sh:0,ok:0,pd:1,rj:0,rr:'',ex:F,ts:4},
                     {id:'l_a3',k:'s',fa:'عرفة',to:'جامعة',hf:'08:00',ht:'',dy:[0],st:0,pr:0,ph:'07733333333',u:'07733333333',sh:1,ok:1,pd:0,rj:0,rr:'',ex:F,ts:3}];
              sb={rpc:async(n,a)=>{__c.push([n,a]);if(window.__fail)return {data:null,error:{message:window.__fail}};return {data:n==='ln_admin'?S.lna:null,error:null}}};0""")
            ck('شريط الخدمات: قسم خطوط مع عدّاد المعلّق', await ev("(()=>{const h=svSeg();return h.includes('خطوط')&&h.includes('(2)')})()"))
            ck('اللوحة: الإعلانات بأرقامها للإدارة بدون زر تشغيل', await ev("(()=>{const h=lnAdm();return !h.includes('تشغيل قسم الخطوط')&&h.includes('نفط الشمال')&&h.includes('07722222222')})()"))
            await ev("window.prompt=()=>'';lnAdmSet('l_a1','rj')")
            ck('رفض بلا سبب: لا يستدعي', await ev("!__c.some(c=>c[0]==='ln_review')&&S.lna[0].pd===1"))
            await ev("window.__fail='forbidden';lnAdmSet('l_a1','ok')");await u.wait_for_timeout(200)
            ck('فشل السيرفر: لا يغيّر الحالة المحلية', await ev("S.lna[0].ok===0&&S.lna[0].pd===1"))
            await ev("window.__fail=0;__c.length=0;lnAdmSet('l_a1','ok')");await u.wait_for_timeout(200)
            ck('قبول: يستدعي ln_review ويحدّث الحالة', await ev("(()=>{const c=__c.find(x=>x[0]==='ln_review');return !!c&&c[1].p_post==='l_a1'&&c[1].p_act==='ok'&&S.lna[0].ok===1&&S.lna[0].pd===0})()"))
            await ev("window.prompt=()=>'بيانات ناقصة';__c.length=0;lnAdmSet('l_a2','rj')");await u.wait_for_timeout(200)
            ck('رفض بسبب: يستدعي ln_review مع السبب', await ev("(()=>{const c=__c.find(x=>x[0]==='ln_review');return !!c&&c[1].p_act==='rj'&&c[1].p_reason==='بيانات ناقصة'&&S.lna[1].rj===1&&S.lna[1].rr==='بيانات ناقصة'})()"))
            ck('العدّاد بعد المراجعة: صفر', await ev("!svSeg().includes('(')||!/خطوط \\(/.test(svSeg())"))
            await ev("S.cfg={};lnFlag()")
            ck('مفتاح القسم: يقلب cfg.lines ويحفظ', await ev("S.cfg.lines===1&&lnOn()&&__saves>=1"))
            await ev("lnFlag()")
            ck('مفتاح القسم: يرجع يطفيه', await ev("!S.cfg.lines"))
            await ev("S.me.role='cs';lnFlag()")
            ck('غير الأدمن (cs) ما يقلب المفتاح ولا يشوف الزر', await ev("!S.cfg.lines&&!lnAdm().includes('تشغيل قسم الخطوط')"))
            # --- Task 8: lines v2 (captain wording, typed number, pickup point and map, publish at once, notifications) ---
            await ev("""window.__c=[];window.__fail=0;window.__saves=0;schedPush=()=>{window.__saves++};window.ask=()=>Promise.resolve(true);const F=Date.now()+1e7;
              S.me={phone:'07711111111',name:'كابتن',role:'user'};S.cfg={lines:1};LNK='d';LNA='';LNM=0;S.lnp={};loc=[35.46,44.39];
              S.ln=[{id:'l_c1',k:'d',fa:'الرشاد',to:'نفط الشمال',hf:'07:00',ht:'',dy:[0,1,2,3,4],st:3,pr:0,ph:'07700000099',sh:1,la:35.47,lo:44.41,ok:1,ex:F,ts:5},
                    {id:'l_p1',k:'s',fa:'القلعة',to:'مصرف',hf:'08:00',ht:'',dy:[0,1,2,3,4],st:0,pr:0,ph:'',sh:0,la:35.45,lo:44.38,ok:1,ex:F,ts:6},
                    {id:'l_p2',k:'s',fa:'عرفة',to:'جامعة',hf:'08:00',ht:'',dy:[0,1,2,3,4],st:0,pr:0,ph:'',sh:1,la:35.5,lo:44.5,ok:1,ex:F,ts:4}];
              S.lnr=[];S.lnm=[];
              sb={rpc:async(n,a)=>{__c.push([n,a]);await new Promise(r=>setTimeout(r,60));if(window.__fail)return {data:null,error:{message:window.__fail}};return {data:n==='ln_save'?a.p.id:(n==='ln_mine'?[]:(n==='ln_inbox'?[]:null)),error:null}}};tab='ln';draw();0""")
            ck('الرئيسية: تبويبين بعداد وبدون شاشة اختيار، وكلمة كابتن بدل كابتن', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('كباتن (1)')&&t.includes('ناس تدور على كابتن (2)')&&t.includes('كابتن')&&!t.includes('سو'+'اق')&&!!document.getElementById('lna')&&t.includes('نفط الشمال')})()"))
            await ev("lnTab('s')")
            ck('تبويب الناس: يعرض الطلبات مع زر المسار لموقعهم', await ev("(()=>{const h=document.getElementById('app').innerHTML;const t=document.getElementById('app').innerText;return t.includes('مصرف')&&t.includes('جامعة')&&[...document.querySelectorAll('#app a')].some(x=>x.href.includes('maps/dir/?api=1&destination=35.45,44.38&origin=35.46,44.39'))&&t.includes('المسار لموقعه')})()"))
            ck('تبويب الكل افتراضي ويعرض كباتن وناس معاً', await ev("(()=>{LNK='a';LNA='';draw();const A=lnRank(S.ln,{area:''});return A.some(p=>p.k==='d')&&A.some(p=>p.k==='s')&&document.getElementById('app').innerText.includes('الكل (')})()"))
            ck('منتقي المنطقة: زر بدل القائمة الأصلية وورقة بحث', await ev("(async()=>{LNK='a';draw();if(document.querySelector('select#lna'))return false;document.getElementById('lna_b').click();await new Promise(r=>setTimeout(r,150));const rows=document.querySelectorAll('#arl .arr').length;areaFilter('zzzz');const hid=document.getElementById('are').hidden===false;areaFilter('');const first=document.querySelector('#arl .arr');first.click();await new Promise(r=>setTimeout(r,100));return rows>10&&hid&&document.getElementById('lna').value===first.dataset.v&&LNA===first.dataset.v})()"))
            await ev("LNA='';lnTab('s')")
            ck('زر نشر خط الكابتن بتبويب الناس', await ev("document.getElementById('app').innerText.includes('أنا كابتن')"))
            await ev("lnMapToggle()")
            ck('الخريطة: تظهر بدبابيس القائمة المعروضة', await ev("(()=>{const el=document.querySelector('#app .lmap');return !!el&&MAPS[el.id].pins.length===2&&MAPS[el.id].cb==='lnPin'})()"))
            await ev("lnPin('l_p1')")
            ck('ضغط الدبوس: يعرض بطاقة الشخص أعلى القائمة', await ev("document.querySelector('#app .lnc').innerText.includes('مصرف')"))
            await ev("lnMapToggle();lnTab('d')")
            # form
            await ev("lnNew('d')")
            ck('نموذج الكابتن: رقم التواصل فاضي (مو رقم الحساب) وخانة الموقع والمسار', await ev("(()=>{const p=document.getElementById('ln_ph');return !!p&&p.value===''&&!!document.getElementById('la')&&!!document.getElementById('lo')&&!!document.querySelector('#app .lmap')&&document.getElementById('app').innerText.includes('انشر الآن')&&!document.getElementById('app').innerText.includes('للمراجعة')})()"))
            await ev("document.getElementById('ln_fa').value='الرشاد';document.getElementById('ln_to').value='نفط الشمال';document.getElementById('ln_ph').value='0770';lnSave()")
            ck('رقم غير صحيح: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('رقم')&&!__c.some(c=>c[0]==='ln_save')"))
            await ev("document.getElementById('ln_ph').value='07701112233';lnSave()")
            ck('بدون موقع: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('موقع')&&!__c.some(c=>c[0]==='ln_save')"))
            await ev("document.getElementById('la').value='35.46';document.getElementById('lo').value='44.39';__c.length=0;window.__sv=Promise.all([lnSave(),lnSave()]);0");await u.wait_for_timeout(500)
            ck('النشر المباشر: استدعاء واحد بالرقم المكتوب والموقع', await ev("(()=>{const c=__c.filter(x=>x[0]==='ln_save');const p=c[0]&&c[0][1].p;return c.length===1&&p.ph==='07701112233'&&p.la===35.46&&p.lo===44.39&&p.k==='d'})()"))
            ck('بعد النشر: توست تم النشر ورجوع لصفحة الخطوط', await ev("tab==='ln'&&(document.querySelector('.tst')||{}).textContent.includes('تم النشر')"))
            await ev("S.lnm=[{id:'l_m1',k:'d',fa:'الرشاد',to:'نفط الشمال',hf:'07:00',ht:'',dy:[0,1,2,3,4],st:3,pr:0,ph:'07701112233',sh:1,la:35.47,lo:44.41,ok:1,rj:0,rr:'',ex:Date.now()+1e7,ts:5},{id:'l_m2',k:'s',fa:'القلعة',to:'مصرف',hf:'08:00',ht:'',dy:[0],st:0,pr:0,ph:'07709998877',sh:0,la:35.45,lo:44.38,ok:0,rj:1,rr:'مخالف',ex:Date.now()+1e7,ts:4}];tab='lnm';draw()")
            ck('خطوطي: منشور وموقوف من الإدارة بالسبب، وبدون بانتظار الموافقة', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('منشور')&&t.includes('تم إيقافه من الإدارة')&&t.includes('مخالف')&&!t.includes('بانتظار الموافقة')})()"))
            await ev("lnEdit('l_m1')")
            ck('تعديل: يحمّل رقمه وموقعه', await ev("document.getElementById('ln_ph').value==='07701112233'&&document.getElementById('la').value==='35.47'"))
            # notifications from the new services
            await ev("""S.nt=[{id:'n1',k:'dlo',to:'07711111111',from:'support',pid:'o1',t:'4000',ts:Date.now()},{id:'n2',k:'dls',to:'07711111111',from:'support',pid:'o1',t:'acc',ts:Date.now()-1},
              {id:'n3',k:'m24h',to:'07711111111',from:'support',pid:'m_1',ts:Date.now()-2},{id:'n4',k:'lnq',to:'07711111111',from:'support',pid:'q_1',ts:Date.now()-3},{id:'n5',k:'lna',to:'07711111111',from:'support',pid:'q_1',t:'y',ts:Date.now()-4}];tab='notif';draw();0""")
            ck('الإشعارات: كل أنواع الخدمات الجديدة تظهر بالقائمة', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('طلب توصيل جديد')&&t.includes('قبل المزود طلبك')&&t.includes('مكانك انخفى')&&t.includes('كابتن يطلب رقمك')&&t.includes('وافق على طلبك')})()"))
            ck('الإشعارات: كل صف يفتح شاشته', await ev("(()=>{const h=document.getElementById('app').innerHTML;return h.includes(\"go('dlvp')\")&&h.includes(\"go('dlm')\")&&h.includes(\"go('m24r')\")&&h.includes(\"go('lnm')\")&&h.includes(\"go('ln')\")})()"))
        except Exception:
            ck('سيناريو الخطوط', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
