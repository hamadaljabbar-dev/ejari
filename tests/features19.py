"""Delivery (water RO / gas): pure helpers, data registration, customer and provider screens, admin review."""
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
            # --- Task 4: data layer and pure helpers ---
            await ev("S.cfg={};S.me={phone:'07700000001',role:'user'};0")
            ck('dlvOn: مخفي افتراضياً', await ev("dlvOn()===false"))
            await ev("S.cfg.dlv=1;0")
            ck('dlvOn: يظهر لما المفتاح شغال', await ev("dlvOn()===true"))
            await ev("S.cfg={};S.me={phone:'07700000002',role:'admin'};0")
            ck('dlvOn: الأدمن يشوفه دائماً', await ev("dlvOn()===true"))
            await ev("S.me={phone:'07700000001',role:'user'};0")
            ck('dlvCover: منطقة مغطاة وغير مغطاة', await ev("dlvCover({ar:['القلعة','الواسطي']},'القلعة')&&!dlvCover({ar:['القلعة']},'الحويجة')&&!dlvCover({},'القلعة')&&!dlvCover(null,'x')"))
            T=lambda p,h:f"dlvOpen({p},new Date(2027,0,3,{h[0]},{h[1]}))"
            ck('dlvOpen: 24 ساعة', await ev(T("{on:1,h24:1}",(3,0))))
            ck('dlvOpen: ضمن 08:00-22:00', await ev(T("{on:1,hf:'08:00',ht:'22:00'}",(12,0))))
            ck('dlvOpen: خارج 08:00-22:00', await ev("!"+T("{on:1,hf:'08:00',ht:'22:00'}",(23,0))+"&&!"+T("{on:1,hf:'08:00',ht:'22:00'}",(7,59))))
            ck('dlvOpen: حدّ النهاية مغلق وحدّ البداية مفتوح', await ev(T("{on:1,hf:'08:00',ht:'22:00'}",(8,0))+"&&!"+T("{on:1,hf:'08:00',ht:'22:00'}",(22,0))))
            ck('dlvOpen: يعبر منتصف الليل 20:00-02:00', await ev(T("{on:1,hf:'20:00',ht:'02:00'}",(23,30))+"&&"+T("{on:1,hf:'20:00',ht:'02:00'}",(1,0))+"&&!"+T("{on:1,hf:'20:00',ht:'02:00'}",(12,0))))
            ck('dlvOpen: on=0 مغلق حتى لو 24 ساعة', await ev("!"+T("{on:0,h24:1}",(3,0))))
            ck('dlvOpen: بدون ساعات وبدون h24 مغلق', await ev("!"+T("{on:1}",(12,0))))
            await ev("""window.L=[{id:'a',ok:1,on:1,h24:1,ar:['القلعة'],rt:{n:2,s:6},pr:[{k:'water',n:'x',p:2000}]},
              {id:'b',ok:1,on:0,ar:['القلعة'],rt:{n:1,s:5},pr:[{k:'water',n:'x',p:1000}]},
              {id:'c',ok:1,on:1,h24:1,ar:['القلعة'],rt:{n:2,s:10},pr:[{k:'water',n:'x',p:3000}]},
              {id:'d',ok:0,on:1,h24:1,ar:['القلعة'],rt:{n:9,s:45},pr:[{k:'water',n:'x',p:500}]},
              {id:'e',ok:1,on:1,h24:1,ar:['الحويجة'],pr:[{k:'water',n:'x',p:100}]},
              {id:'f',ok:1,on:1,h24:1,ar:['القلعة'],rt:{n:2,s:10},pr:[{k:'water',n:'x',p:1500}]}];0""")
            ck('dlvRank: يستبعد غير المعتمد وغير المغطي', await ev("dlvRank(L,'القلعة').map(p=>p.id).sort().join()==='a,b,c,f'"))
            ck('dlvRank: المفتوح أولاً ثم التقييم ثم الأرخص', await ev("dlvRank(L,'القلعة').map(p=>p.id).join()==='f,c,a,b'"))
            ck('dlvRank: لا يغيّر القائمة الأصلية', await ev("L.map(p=>p.id).join()==='a,b,c,d,e,f'"))
            ck('dlvTotal: (2*1500)+500 = 3500', await ev("JSON.stringify(dlvTotal({fee:500,pr:[{p:1500},{p:7000}]},[{i:0,q:2}]))===JSON.stringify({sub:3000,fee:500,tot:3500})"))
            ck('dlvTotal: يتجاهل الفهرس الغلط والكمية خارج 1-20', await ev("dlvTotal({fee:0,pr:[{p:100}]},[{i:5,q:1},{i:0,q:0},{i:0,q:21},{i:0,q:3}]).tot===300"))
            ck('تسجيل الجداول: RO وAP وWR صح، وبدون PUB/PRIV', await ev("typeof RO.dlv_providers==='function'&&typeof RO.dlv_orders==='function'&&typeof AP.dlv_providers==='function'&&typeof AP.dlv_orders==='function'&&WR.dlv_providers==='iu'&&!('dlv_orders' in WR)&&!PUB.includes('dlv_providers')&&!PRIV.includes('dlv_orders')&&!PRIV.includes('dlv_providers')&&!PUB.includes('dlv_orders')"))
            ck('AP/RO: يرجّعون نفس الصفوف', await ev("(()=>{AP.dlv_providers([{id:'0771',data:{n:'ماء'}}]);AP.dlv_orders([{id:'o1',data:{st:'new'}}]);return S.dlp[0].id==='0771'&&S.dlo[0].id==='o1'&&RO.dlv_providers()[0].id==='0771'&&RO.dlv_orders()[0].data.st==='new'})()"))
            ck('تسجيل الخروج يفرّغ بيانات التوصيل', await ev("(()=>{clearSession();return S.dlp.length===0&&S.dlo.length===0})()"))
            # --- Task 5: customer screens ---
            await ev("""pull=async()=>0;window.__c=[];window.__ask=0;
              S.me={phone:'07755555555',name:'زبون',role:'user'};S.cfg={dlv:1};DLK='water';DLA='القلعة';DLP=null;DLC=[];DLSH=0;DLN='';DLCID='';
              S.dlp=[{id:'07711111111',n:'مياه الصفاء',ks:['water'],ar:['القلعة','الواسطي'],ok:1,on:1,h24:1,fee:500,wa:'07711111111',rt:{n:2,s:10},pr:[{k:'water',n:'جالون 20 لتر',p:1500,u:'جالون'},{k:'water',n:'قنينة',p:500,u:'قنينة'}]},
                     {id:'07722222222',n:'غاز الأمل',ks:['gas'],ar:['القلعة'],ok:1,on:1,h24:1,fee:0,pr:[{k:'gas',n:'جيم غاز',p:7000,u:'جيم'}]},
                     {id:'07733333333',n:'ماء الحويجة',ks:['water'],ar:['الحويجة'],ok:1,on:1,h24:1,fee:0,pr:[{k:'water',n:'جالون',p:1000}]}];
              S.dlo=[];sb={rpc:async(n,a)=>{__c.push([n,a]);await new Promise(r=>setTimeout(r,60));return window.__fail?{data:null,error:{message:window.__fail}}:{data:'oid1',error:null}}};0""")
            ck('dlvEntry: يظهر مع المفتاح ويختفي بدونه', await ev("(()=>{const a=dlvEntry();S.cfg={};const b=dlvEntry();S.cfg={dlv:1};return a.includes('توصيل')&&a.includes(\"go('dlv')\")&&b===''})()"))
            ck('الرئيسية: بطاقة التوصيل تظهر تحت الهيرو', await ev("(()=>{tab='home';detail=null;draw();return !!document.querySelector('#app [onclick*=\"go(\\'dlv\\')\"]')})()"))
            await ev("tab='dlv';DLSH=0;draw()")
            ck('dlvHome: خيارات ماء/غاز والمنطقة', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('ماء صافي (RO)')&&t.includes('غاز')&&!!document.getElementById('dla')})()"))
            await ev("dlvShow()")
            ck('dlvList: يعرض مزودي الماء بالمنطقة فقط', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('مياه الصفاء')&&!t.includes('غاز الأمل')&&!t.includes('ماء الحويجة')})()"))
            await ev("DLK='gas';DLA='الحويجة';DLSH=1;draw()")
            ck('لا مزودين: رسالة وزر جرب منطقة ثانية', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('ما اكو مزودين بمنطقتك هسه')&&t.includes('جرب منطقة ثانية')})()"))
            await ev("DLK='water';DLA='القلعة';DLSH=1;DLP=null;draw();dlvOpenP('07711111111')")
            ck('dlvProv: تفاصيل المزود والمنتجات وزر الإرسال', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('جالون 20 لتر')&&t.includes('قنينة')&&!!document.getElementById('dlvb')})()"))
            await ev("dlvQ(0,1);dlvQ(0,1);dlvQ(1,1);dlvQ(1,-1);dlvQ(1,-1)")
            ck('السلة: قطعتين من 1500 + توصيل 500 = 3500', await ev("JSON.stringify(DLC)===JSON.stringify([{i:0,q:2}])&&dlvTotal(S.dlp[0],DLC).tot===3500&&document.getElementById('app').innerText.replace(/\\D/g,'').includes('3500')|| document.getElementById('dlvb').innerText.includes(iqd(3500))"))
            await ev("for(let k=0;k<30;k++)dlvQ(0,1);0")
            ck('السلة: الكمية ما تتعدى 20', await ev("DLC[0].q===20"))
            await ev("DLC=[{i:0,q:2}];DLN='';document.getElementById('dln')&&0;draw();0")
            await ev("window.__sends=Promise.all([dlvSend(),dlvSend()]);0");await u.wait_for_timeout(400)
            ck('dlvSend: بضغطتين يسوي استدعاء وحد بالمعاملات الصحيحة', await ev("(()=>{const c=__c.filter(x=>x[0]==='dlv_order');const a=(c[0]||[0,{}])[1];return c.length===1&&a.p_prov==='07711111111'&&JSON.stringify(a.p_items)===JSON.stringify([{i:0,q:2}])&&a.p_area==='القلعة'&&typeof a.p_la==='number'&&/^[A-Za-z0-9_-]{8,40}$/.test(a.p_cid)})()"))
            ck('بعد الإرسال: تفرغ السلة وينتقل لطلباتي', await ev("DLC.length===0&&tab==='dlm'"))
            await ev("__c.length=0;S.dlo=[];DLK='water';DLA='القلعة';DLP='07711111111';DLC=[{i:0,q:1}];tab='dlv';DLSH=1;S.me={guest:1,phone:'g1',name:'زائر'};window.ask=(m)=>{__ask++;return Promise.resolve(false)};draw();0")
            await ev("dlvSend()");await u.wait_for_timeout(200)
            ck('الزائر: يتصفح، وعند الإرسال تظهر شاشة الدخول بدل الطلب', await ev("__ask===1&&__c.length===0"))
            await ev("S.me={phone:'07755555555',name:'زبون',role:'user'};window.__fail='provider_closed';DLC=[{i:0,q:1}];DLCID='';0")
            await ev("dlvSend()");await u.wait_for_timeout(300)
            ck('خطأ من السيرفر: رسالة مفهومة والزر يرجع شغال', await ev("(()=>{const t=(document.querySelector('.tst')||{}).textContent||'';return t.includes('مغلق')&&DLC.length===1&&!DLBUSY})()"))
            await ev("window.__fail=0;DLCID='';__c.length=0;0")
            await ev("S.dlo=[{id:'o1',u:'07755555555',pv:'07711111111',k:'water',it:[{n:'جالون 20 لتر',p:1500,q:2}],tot:3500,ar:'القلعة',st:'new',ts:Date.now()},{id:'o2',u:'07755555555',pv:'07711111111',k:'water',it:[{n:'قنينة',p:500,q:1}],tot:1000,ar:'القلعة',st:'done',ts:Date.now()-1e5},{id:'o3',u:'07755555555',pv:'07711111111',k:'water',it:[{n:'قنينة',p:500,q:1}],tot:1000,ar:'القلعة',st:'rej',ts:Date.now()-2e5},{id:'o4',u:'07700000000',pv:'07711111111',k:'water',it:[],tot:1,ar:'x',st:'new',ts:1}];tab='dlm';draw()")
            ck('طلباتي: حالات وأزرار حسب الحالة وطلبات غيري مخفية', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('بانتظار رد المزود')&&t.includes('تم التسليم')&&t.includes('إلغاء الطلب')&&t.includes('جرب مزود ثاني')&&!!document.querySelector('[onclick*=\"dlvRateSend\"]')&&document.querySelectorAll('#app .card').length>=3&&!t.includes('x')})()"))
            await ev("window.ask=()=>Promise.resolve(true);dlvCancel('o1')");await u.wait_for_timeout(250)
            await ev("dlvRateSend('o2',5)");await u.wait_for_timeout(250)
            ck('إلغاء وتقييم: يستدعيان الدوال بالمعاملات الصحيحة', await ev("JSON.stringify(__c.map(x=>[x[0],x[1]]))===JSON.stringify([['dlv_cancel',{p_order:'o1'}],['dlv_rate',{p_order:'o2',p_stars:5,p_note:''}]])"))
            await ev("S.cfg={};tab='dlv';draw()")
            ck('المفتاح مطفي: القسم غير متاح للزبون', await ev("!document.getElementById('dla')"))
        except Exception:
            ck('سيناريو التوصيل', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
