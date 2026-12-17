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
            # --- Task 3: pure helpers and registration ---
            await ev("S.cfg={};S.me={phone:'07700000001',role:'user'};0")
            ck('lnOn: مخفي افتراضياً', await ev("lnOn()===false"))
            await ev("S.cfg.lines=1;0")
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
              S.lnr=[{id:'q_1',post:'l_s3',dpost:'l_d1',st:'y',ts:1,role:'out',d:S.ln[5]}];
              sb={rpc:async(n,a)=>{__c.push([n,a]);await new Promise(r=>setTimeout(r,60));if(window.__fail)return {data:null,error:{message:window.__fail}};return {data:n==='ln_phone'?'07766667777':(n==='ln_ask'?'q_new':null),error:null}}};0""")
            ck('lnEntry: يظهر مع المفتاح ويختفي بدونه', await ev("(()=>{const a=lnEntry();S.cfg={};const b=lnEntry();S.cfg={lines:1};return a.includes('خطوط')&&a.includes(\"go('ln')\")&&b===''})()"))
            ck('الرئيسية: بطاقة خطوط تظهر', await ev("(()=>{tab='home';detail=null;draw();return !!document.querySelector('#app [onclick*=\"go(\\'ln\\')\"]')})()"))
            await ev("tab='ln';draw()")
            ck('تبويب السواق: المعتمد الحي فقط', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('نفط الشمال')&&t.includes('مديرية التربية')&&!t.includes('مكان قديم')&&!t.includes('مصرف الرافدين')})()"))
            ck('بطاقة السواق: اتصال بالرقم، مقاعد، سعر شهري', await ev("(()=>{const t=document.getElementById('app').innerText;return !!document.querySelector('#app a[href=\"tel:07700000099\"]')&&t.includes('3')&&t.includes('من الأحد إلى الخميس')})()"))
            ck('بطاقة السواق: سطر لكل معلومة بدون أسهم وساعة بالعربي', await ev("(()=>{const c=document.querySelector('#app .lnc').innerText;return c.includes('من:')&&c.includes('إلى:')&&c.includes('الساعة')&&c.includes('7 الصبح')&&!c.includes('←')&&!c.includes('07:00')})()"))
            ck('زر نشر الطلب يظهر بتبويب السواق', await ev("document.getElementById('app').innerHTML.includes(\"lnNew('s')\")"))
            await ev("lnTab('')")
            ck('أول شاشة: زرّين كبار بكلام الناس بدون قوائم', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('شنو تريد')&&t.includes('أدوّر على سواق')&&t.includes('أنا سواق')&&!document.querySelector('#app .lnc')&&!document.getElementById('lna')})()"))
            await ev("lnTab('s')")
            ck('كرت الباحث: زر أريد أتواصل ويّاه مع سطر شرح', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('أريد أتواصل ويّاه')&&t.includes('راح يوصله تنبيه')&&!t.includes('اطلب الرقم')})()"))
            ck('تبويب الباحثين: زر نشر خط السواق', await ev("document.getElementById('app').innerHTML.includes(\"lnNew('d')\")"))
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
            ck('خطأ not_driver: رسالة عربية', await ev("(document.querySelector('.tst')||{}).textContent.includes('سواق')"))
            await ev("window.__fail=0;S.me={guest:1,phone:'g1',name:'زائر'};window.__ask=0;window.ask=(m)=>{__ask++;return Promise.resolve(false)};window.__c.length=0;lnAsk('l_s1')");await u.wait_for_timeout(200)
            ck('الزائر: طلب الرقم يفتح شاشة الدخول', await ev("__ask>=1&&!__c.some(c=>c[0]==='ln_ask')"))
            await ev("S.cfg={};S.me={phone:'07755555555',role:'user'};tab='ln';draw()")
            ck('القسم مخفي: رسالة غير متوفر', await ev("document.getElementById('app').innerText.includes('القسم غير متوفر')"))
            # --- Task 5: publish, my posts, incoming requests ---
            await ev("""window.__c=[];window.__fail=0;window.ask=()=>Promise.resolve(true);const F=Date.now()+1e7;
              S.me={phone:'07711111111',name:'سواق',role:'user'};S.cfg={lines:1};
              window.__mine=[{id:'l_m1',k:'d',fa:'الرشاد',to:'نفط الشمال',hf:'07:00',ht:'15:00',dy:[0,1,2,3,4],st:3,pr:50000,ph:'07711111111',sh:1,ok:1,pd:0,rj:0,rr:'',ex:F,ts:5},
                 {id:'l_m2',k:'d',fa:'عرفة',to:'التربية',hf:'07:30',ht:'',dy:[0,2],st:2,pr:0,ph:'07711111111',sh:1,ok:0,pd:1,rj:0,rr:'',ex:F,ts:4},
                 {id:'l_m3',k:'s',fa:'القلعة',to:'المصرف',hf:'08:00',ht:'',dy:[0,1,2,3,4],st:0,pr:0,ph:'07711111111',sh:0,ok:0,pd:0,rj:1,rr:'الوقت غير واضح',ex:F,ts:3},
                 {id:'l_m4',k:'s',fa:'تسعين',to:'المستشفى',hf:'08:00',ht:'',dy:[0,1,2,3,4],st:0,pr:0,ph:'07711111111',sh:0,ok:1,pd:0,rj:0,rr:'',ex:1,ts:2}];
              window.__inb=[{id:'q_1',post:'l_m4',dpost:'l_x',st:'w',ts:9,role:'in',d:{id:'l_x',k:'d',fa:'الرشاد',to:'نفط الشمال',hf:'07:00',ht:'',dy:[0,1,2,3,4],st:3,pr:0,ph:'07700000055',ok:1,ex:F,ts:1}}];
              S.lnm=__mine.slice();S.lnr=__inb.slice();S.ln=[];S.lnp={};
              sb={rpc:async(n,a)=>{__c.push([n,a]);await new Promise(r=>setTimeout(r,60));if(window.__fail)return {data:null,error:{message:window.__fail}};return {data:n==='ln_mine'?window.__mine:n==='ln_inbox'?window.__inb:(n==='ln_save'?a.p.id:null),error:null}}};tab='set';draw();0""")
            ck('الإعدادات: صف خطوطي', await ev("document.getElementById('app').innerText.includes('خطوطي')"))
            await ev("tab='lnm';draw()")
            ck('خطوطي: الحالات الأربع', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('معتمد وظاهر')&&t.includes('بانتظار الموافقة')&&t.includes('الوقت غير واضح')&&t.includes('منتهي')})()"))
            ck('طلبات الأرقام: بطاقة السواق وزرا أوافق وارفض', await ev("(()=>{const h=document.getElementById('app').innerHTML;return h.includes('07700000055')&&h.includes(\"lnAnswer('q_1',true)\")&&h.includes(\"lnAnswer('q_1',false)\")})()"))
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
            ck('الباحث: لا مقاعد ولا سعر ولا إضافات للسواق', await ev("!document.getElementById('ln_st')&&!document.getElementById('ln_pr')"))
            await ev("lnNew('d')")
            ck('نموذج السواق: مقاعد وسعر، وتنبيه ظهور الرقم', await ev("!!document.getElementById('ln_st')&&!!document.getElementById('ln_pr')&&document.getElementById('app').innerText.includes('07711111111')&&!document.getElementById('ln_sh')"))
            ck('السواق: أزرار مقاعد 1-8 والسعر والعودة تحت إضافات', await ev("(()=>{const h=document.getElementById('app').innerHTML;const d=document.querySelector('#app details');return h.includes('lnSeat(8)')&&h.includes('lnSeat(1)')&&!!d&&d.innerText.includes('إضافات')&&d.contains(document.getElementById('ln_pr'))&&d.contains(document.getElementById('ln_ht'))})()"))
            await ev("lnSeat(5)")
            ck('زر المقاعد: يحدّث القيمة', await ev("document.getElementById('ln_st').value==='5'&&LNR.st==5"))
            await ev("lnSeat(3)")
            await ev("document.getElementById('ln_fa').value='الرشاد';document.getElementById('ln_to').value='';lnSave()")
            ck('بدون وجهة: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('لوين')&&!__c.some(c=>c[0]==='ln_save')"))
            await ev("document.getElementById('ln_to').value='نفط الشمال';LNR.dy=[];lnSave()")
            ck('بدون أيام: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('يوم')&&!__c.some(c=>c[0]==='ln_save')"))
            await ev("LNR.dy=[0,1];document.getElementById('ln_st').value='9';lnSave()")
            ck('مقاعد خارج 1-8: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('مقاعد')&&!__c.some(c=>c[0]==='ln_save')"))
            await ev("__c.length=0;document.getElementById('ln_st').value='3';document.getElementById('ln_pr').value='40000';window.__sends=Promise.all([lnSave(),lnSave()]);0");await u.wait_for_timeout(500)
            ck('إرسال صحيح: استدعاء واحد (ضغطة مزدوجة) بالمعاملات', await ev("(()=>{const c=__c.filter(x=>x[0]==='ln_save');const p=c[0]&&c[0][1].p;return c.length===1&&/^l_/.test(p.id)&&p.k==='d'&&p.fa==='الرشاد'&&p.to==='نفط الشمال'&&JSON.stringify(p.dy)==='[0,1]'&&p.st===3&&p.pr===40000&&p.hf==='07:00'})()"))
            ck('بعد الإرسال: يرجع لخطوطي', await ev("tab==='lnm'"))
            await ev("lnNew('s');document.getElementById('ln_to').value='مصرف';document.getElementById('ln_fa').value='القلعة';__c.length=0;window.__fail='limit';lnSave()");await u.wait_for_timeout(300)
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
            ck('اللوحة: زر التشغيل والإعلانات بأرقامها للإدارة', await ev("(()=>{const h=lnAdm();return h.includes('تشغيل قسم الخطوط')&&h.includes('نفط الشمال')&&h.includes('07722222222')})()"))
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
        except Exception:
            ck('سيناريو الخطوط', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
