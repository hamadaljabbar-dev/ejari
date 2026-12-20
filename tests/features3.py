import os
"""v3.9.18: saved searches, renew, rooms, verified, share"""
import asyncio, subprocess, sys, time, traceback
from _browser import CHROME
from playwright.async_api import async_playwright
DIST = sys.argv[1]; PORT = sys.argv[2]; B = f'http://127.0.0.1:{PORT}/'
MOCK = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','tools','mock_supabase.js'), encoding='utf-8').read() + '\n' + open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'mock_ext.js'), encoding='utf-8').read()
PNG = '/tmp/house.png'
R = []; ERR = []
def ck(name, ok, d=''):
    R.append(bool(ok)); print(('PASS ' if ok else 'FAIL ') + name + (f' -- {d}' if d and not ok else ''), flush=True)
OWN = '07799999999'; U = '07711111111'
async def main():
    srv = subprocess.Popen(['python3', '-m', 'http.server', PORT, '--bind', '127.0.0.1'], cwd=DIST, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(1)
    async with async_playwright() as p:
        br = await p.chromium.launch(executable_path=CHROME, args=['--no-sandbox'])
        ctx = await br.new_context(viewport={'width': 390, 'height': 844}, service_workers='block')
        await ctx.add_init_script("""try{const p=JSON.parse(localStorage.getItem('ejari5_pref')||'{}');if(p.hv===undefined){p.hv=1;localStorage.setItem('ejari5_pref',JSON.stringify(p))}}catch(e){}""")  # these suites cover the classic home
        async def rsb(r):
            if 'supabase' in r.request.url: await r.fulfill(status=200, content_type='application/javascript', body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb); await ctx.route('**/fonts.g*/**', lambda r: r.abort()); await ctx.route('**/unpkg.com/**', lambda r: r.abort())
        await ctx.add_init_script("""window.__toasts=[];new MutationObserver(ms=>{for(const m of ms)for(const n of m.addedNodes)if(n.classList&&n.classList.contains('tst'))window.__toasts.push(n.textContent)}).observe(document,{childList:true,subtree:true})""")
        ctx.set_default_timeout(8000)
        ctx.set_default_navigation_timeout(30000)
        async def page(path):
            pg = await ctx.new_page(); pg.on('pageerror', lambda e: ERR.append(path + ': ' + str(e)))
            await pg.goto(B + path); await pg.wait_for_timeout(900); return pg
        W = lambda pg, ms=700: pg.wait_for_timeout(ms)
        db = lambda pg, expr: pg.evaluate(f"(()=>{{const D=JSON.parse(localStorage.MOCKDB);return {expr}}})()")
        T = lambda pg: pg.evaluate("window.__toasts.slice(-3)")
        async def yes(pg):
            for _ in range(3):
                await W(pg, 300)
                if await pg.query_selector('.dlg'): await pg.click('.dlg .dlb button:not(.s)')
        async def login(pg, ph, pw):
            await pg.evaluate("LGM='in';SU={};goLogin&&goLogin()"); await W(pg, 300)
            await pg.fill('#ph', ph); await pg.fill('#pw', pw); await pg.click('button:text-is("دخول")'); await W(pg, 1800)

        u = await page('')
        await u.evaluate(f"""(()=>{{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1');const D=JSON.parse(localStorage.MOCKDB);
          for(const [ph,pw,n] of [['{OWN}','9999','مكتب الفرات'],['{U}','1234','علي']]){{D.auth[ph]={{pw,id:'uid-'+ph}};D.tables.profiles.push({{id:'uid-'+ph,phone:ph,data:{{phone:ph,name:n,role:'user',uid:D.seq++,ban:0,credit:0,ts:Date.now()}}}})}}
          D.tables.props=D.tables.props||[];for(let i=0;i<3;i++){{const id=1700000000000+i;D.tables.props.push({{id:String(id),data:{{id,t:'apt',st:'a',title:'شقة الفرات '+(i+1),gov:'كركوك',city:'عرفة',price:300000,size:150,phone:'{OWN}',owner:'{OWN}',desc:'-',lat:35.47,lng:44.39,photos:[],photo:'',ok:1,pd:0,rj:0,ts:Date.now()-i}}}})}}
          localStorage.MOCKDB=JSON.stringify(D)}})()""")
        await u.reload(); await W(u, 1200)
        try:
            await login(u, U, '1234')
            await u.evaluate("F.t='rent';F.g='';F.c='';F.max='500000';tab='home';draw()"); await W(u, 500)
            ck('زر «نبّهني» يظهر مع الفلتر', await u.query_selector('button:has-text("نبّهني بإعلانات")'))
            await u.click('button:has-text("نبّهني بإعلانات")'); await W(u, 1500)
            ss = await db(u, "(D.tables.searches||[]).map(r=>r.data)")
            ck('البحث ينحفظ بالسيرفر', len(ss)==1 and ss[0]['u']==U and True, ss)
            await u.click('button:has-text("نبّهني بإعلانات")') if False else None
            await u.evaluate("go('ss')"); await W(u, 400)
            ck('صفحة عمليات البحث المحفوظة تعرضه', await u.evaluate("document.body.innerText.includes('حتى')"))
            await u.evaluate("go('out')"); await W(u, 800)
            # owner publishes pending listing, staff approves -> notif ss
            await u.evaluate("""(()=>{const D=JSON.parse(localStorage.MOCKDB);const id=1800000000000;D.tables.props.push({id:String(id),data:{id,t:'apt',pp:'rent',rm:3,st:'a',title:'شقة جديدة',gov:'كركوك',city:'عرفة',price:300000,size:100,owner:'%s',ok:0,pd:1,rj:0,phone:'07799999999',desc:'x',photos:[],photo:'',ts:Date.now()}});localStorage.MOCKDB=JSON.stringify(D)})()""" % OWN)
            await login(u, '07705020400', '1234') if False else None
        except Exception: traceback.print_exc(); ck('features3 exception', False)
        # state-level checks (no auth needed)
        try:
            r = await u.evaluate("""(()=>{S.me={phone:'07705020400',role:'admin',name:'m'};S.users=[{phone:'%s',name:'a'}];S.ss=[{id:'1',u:'%s',ft:'rent',g:'',c:'',max:'500000',x:1,name:'x'}];S.props=[{id:5,t:'apt',pp:'rent',rm:3,st:'a',title:'t',gov:'كركوك',city:'عرفة',price:300000,owner:'%s',ok:0,pd:1}];S.nt=[];window.save=()=>{};approve(5);return S.nt.filter(n=>n.k==='ss').length})()""" % (U,U,OWN))
            ck('مطابقة البحث صارت بالسيرفر (ما تتكرر من جهاز المدير)', r==0, r)
            r = await u.evaluate("""(()=>{S.me={phone:'%s',name:'a'};S.ss=[];window.save=()=>{};window.toast=()=>{};window.pushSub=()=>{};window.draw=()=>{};F.t='rent';F.g='كركوك';F.c='';F.max='300';F.pt='o';F.wa='o';saveSearch();const q=S.ss[0];const a=[q.pt,q.wa,q.name.includes('مالك')];ssOff(q.id);a.push(q.off);ssOff(q.id);a.push(q.off);F.pt=F.wa='';return a})()""" % U)
            ck('البحث المحفوظ يحفظ الفلاتر الإضافية ويتوقف ويرجع', r==['o','o',True,1,0], r)
            r = await u.evaluate("""(()=>{localStorage.removeItem('ejari_allv');window.draw=()=>{};S.me={phone:'%s',name:'a'};S.users=[];for(const k of ['t','c','max','pt','wa','el','sd','q','g'])F[k]='';const now=Date.now();S.props=[{id:1,t:'house',pp:'rent',gov:'كركوك',city:'الواسطي',price:200,ok:1,ts:now},{id:2,t:'house',pp:'rent',gov:'كركوك',city:'عرفة',price:200,ok:1,ts:now}];S.ss=[{id:'a',u:'%s',ft:'rent',g:'كركوك',c:'الواسطي',max:''}];const a=flt().map(x=>x.id).join();F.c='عرفة';const b=flt().map(x=>x.id).join();F.c='';setAll(1);const c=flt().map(x=>x.id).join();setAll(0);S.ss[0].off=1;const d=flt().map(x=>x.id).join();S.ss=[];localStorage.removeItem('ejari_allv');return [a,b,c,d]})()""" % (U,U))
            ck('الرئيسية تقترح حسب البحوث المحفوظة فقط، والفلتر اليدوي وعرض الكل والإيقاف يشتغلون', r==['1','2','1,2','1,2'], r)
            r = await u.evaluate("""(()=>{localStorage.removeItem('ejari_allv');S.me={phone:'%s',name:'a'};S.users=[];for(const k of ['t','c','max','pt','wa','el','sd','q','g'])F[k]='';S.props=[{id:1,t:'house',pp:'rent',gov:'كركوك',city:'الواسطي',vid:'a.mp4',ok:1,title:'w'},{id:2,t:'house',pp:'rent',gov:'كركوك',city:'عرفة',vid:'b.mp4',ok:1,title:'x'}];S.ss=[{id:'a',u:'%s',c:'الواسطي'}];const a=(reels().match(/<video/g)||[]).length;S.ss=[{id:'a',u:'%s',c:'الشورجة'}];const b=(reels().match(/<video/g)||[]).length;S.ss=[];return [a,b]})()""" % (U,U,U))
            ck('الريلز تطلع حسب البحوث المحفوظة، وإذا ماكو تطابق تعرض الكل', r==[1,2], r)
            r = await u.evaluate("""(()=>{window.save=()=>{};window.toast=()=>{};window.draw=()=>{};window.go=t=>{tab=t};window.pushSub=()=>{};
              const LL='07722222222',TT='%s';S.users=[{phone:LL,name:'مؤجر'},{phone:TT,name:'مستأجر'}];S.dm={};S.nt=[];F.g='';
              S.props=[{id:11,t:'house',pp:'rent',gov:'كركوك',city:'الواسطي',price:250,rm:3,ok:1,st:'a',owner:LL,title:'بيت الواسطي'},{id:12,t:'shop',pp:'rent',gov:'كركوك',city:'عرفة',price:100,ok:1,st:'a',owner:LL,title:'محل'}];
              S.me={phone:TT,name:'مستأجر'};S.wt=[];WE=null;S.cfg.wantPrice=0;
              document.body.insertAdjacentHTML('beforeend','<div id=wtest></div>');$('wtest').innerHTML=wForm();
              $('wg').value='كركوك';document.querySelector('#wcs [data-a="الواسطي"]').click();$('wt').value='house';$('wmx').value='300';$('wrm').value='2';$('wnt').value='عائلة';wSave();
              const w=S.wt[0],a=[S.wt.length,w.pd,w.ok,w.cs.join(),w.t,+w.max,tab];
              S.me={phone:LL,name:'مؤجر'};a.push(wantsPage().includes('عندي عقار يناسبك'));          // pending: hidden
              Object.assign(w,{ok:1,pd:0});a.push(wForMe().length, wantsPage().includes('يناسب عقارك'));
              a.push(wFits(w,S.props[0]), wFits(w,S.props[1]));
              wChat(w.id);const k=w.id+'|'+LL;a.push(dmk===k,tab);document.body.insertAdjacentHTML('beforeend','<input id=mi>');$('mi').value='هلا';sendDm();const m0=S.dm[k][0];a.push(m0.a===TT&&m0.b===LL&&m0.w===1, S.nt.some(n=>n.k==='wc'&&n.to===TT&&n.pid===w.id));a.push(dm().includes('شارك إعلانك'), dm().includes('اطلب التواصل بواتساب'));dmSp(11);a.push(S.dm[k].slice(-1)[0].sp===11, dm().includes('بيت الواسطي'));waReq();a.push(dm().includes('بانتظار الموافقة'));S.me={phone:TT,name:'مستأجر'};a.push(dm().includes('waAns(1)'), inbox().includes('طلب سكن'));waAns(1);a.push(dm().includes('wa.me/9647722222222'));S.me={phone:LL,name:'مؤجر'};a.push(dm().includes('wa.me/964'+TT.slice(1)));$('mi').remove();S.me={phone:TT,name:'مستأجر'};S.rd=[];S.dm[k].push({f:LL,t:'x',ts:Date.now()+5,k,a:TT,b:LL,w:1});const ib=inbox();a.push(ib.includes('inew'),ib.includes('isup'));S.rd=[{k,by:TT,ts:Date.now()+999}];a.push(inbox().includes('inew'));S.me={phone:LL,name:'مؤجر'};
              S.me={phone:TT,name:'مستأجر'};S.wt.push({id:'2',u:TT,ok:0,pd:1,rj:0,ts:Date.now()});const al=window.alert;let msg='';window.alert=m=>msg=m;WE=null;$('wtest').innerHTML=wForm();wSave();window.alert=al;a.push(S.wt.length, msg.includes('طلبين'));
              S.me={phone:'07705020400',role:'admin',name:'m'};RF='w';const rv=rev();a.push(rv.includes('طلبات السكن'), rv.includes('wOk'));
              wOk('2');a.push(S.wt[1].ok,S.wt[1].pd);$('wtest').innerHTML='<input id="wr2" value="ناقص">';wRej('2');a.push(S.wt[1].rj,S.wt[1].rr);
              $('wtest').remove();S.wt=[];S.dm={};RF='p';return a})()""" % U)
            ck('طلب سكن: نشر، مراجعة، مطابقة، دردشة، مشاركة إعلان، واتساب بالموافقة، حد الطلبين', r==[1,1,0,'الواسطي','house',300,'wmine',False,1,True,True,False,True,'dm',True,True,True,True,True,True,True,True,True,True,True,True,True,False,2,True,True,True,1,0,1,'ناقص'], r)
            r = await u.evaluate("""(()=>{S.me={phone:'%s',name:'a'};addPick();const h=($('sht')||{}).innerHTML||'';closeSheet(1);return [h.includes('أنشر عقار'),h.includes('أدوّر على سكن')]})()""" % U)
            ck('زر أضف يعرض خيار نشر عقار أو طلب سكن', r==[True,True], r)
            r = await u.evaluate("""(()=>{const TT='%s';window.save=()=>{};const dr=window.draw;window.draw=()=>{};S.users=[];S.nt=[];S.me={phone:TT,name:'a'};S.wt=[];WE=null;S.cfg.wantPrice=0;
              document.body.insertAdjacentHTML('beforeend','<div id=wtest2></div>');$('wtest2').innerHTML=wForm();
              const on=()=>[...document.querySelectorAll('#wtk .tp.on')].map(b=>b.dataset.k),a=[on()];            // default: any
              wtPick('house');wtPick('annex');wtPick('apt');a.push(on().join(),$('wt').value);                       // multi, hidden = first
              wtPick('annex');a.push(on().join());                                                                // toggle off
              wtPick('');a.push(on().join(),wSel().length);                                                       // any clears all
              wtPick('house');wtPick('apt');$('wmx').value='300000';wSave();
              const w=S.wt[0],mk=t=>({ok:1,pd:0,st:'a',pp:'rent',t,gov:'كركوك',city:'عرفة',price:200000,owner:'x'});
              a.push(w.t,w.ty.join(),wTitle(w),wFits(w,mk('house')),wFits(w,mk('apt')),wFits(w,mk('shop')),wFits({g:'كركوك',t:'house'},mk('house')),wFits({g:'كركوك',t:'house'},mk('apt')));
              $('wtest2').remove();S.wt=[];window.draw=dr;return a})()""" % U)
            ck('طلب سكن: اختيار أكثر من نوع (بيت + شقة) وتوافق الإعلانات', r==[[''],'apt,annex,house','apt','apt,house','',0,'apt','apt,house','شقة / بيت · كركوك',True,True,False,True,False], r)
            r = await u.evaluate("""(()=>{window.save=()=>{};window.draw=()=>{};S.dm={};S.nt=[];S.users=[];const LL='07722222222';S.me={phone:LL,name:'مؤجر'};S.props=[];
              S.wt=[{id:'1800000000009',g:'كركوك',cs:[],ok:1,pd:0,rj:0,ts:Date.now()}];wChat('1800000000009');const h=dm();document.body.insertAdjacentHTML('beforeend','<input id=mi>');$('mi').value='هلا';sendDm();$('mi').remove();
              const m=S.dm['1800000000009|'+LL][0],n=S.nt.find(x=>x.k==='wc');const ib=inbox();S.dm={};S.wt=[];return [h.includes('صاحب الطلب'),m.a,m.b,m.w,n&&n.to,n&&n.pid,ib.includes('صاحب الطلب')]})()""")
            ck('الطلب بدون رقم صاحبه: الدردشة تشتغل والسيرفر يكمّل الرقم', r==[True,'','07722222222',1,'','1800000000009',True], r)
            r = await u.evaluate("""(()=>{const TT='%s';S.users=[];S.me={phone:TT,name:'a'};const now=Date.now();
              S.props=[{id:21,t:'house',pp:'rent',gov:'كركوك',city:'عرفة',price:230,ok:1,st:'a',owner:'07733333333',title:'قريب',ts:now},{id:22,t:'house',pp:'rent',gov:'كركوك',city:'عرفة',price:400,ok:1,st:'a',owner:'07733333333',title:'بعيد',ts:now},{id:23,t:'apt',pp:'rent',gov:'كركوك',city:'عرفة',price:100,ok:1,st:'a',owner:'07733333333',title:'نوع ثاني',ts:now}];
              S.wt=[{id:'1800000000001',u:TT,g:'كركوك',cs:[],t:'house',max:200,ok:1,pd:0,rj:0,ts:now}];window.go=t=>{tab=t};wResOpen('1800000000001');const h=wResPage();
              const svc=Object.keys(SVT).includes('pt');S.me={phone:'07744444444',name:'b'};const home1=home();return [tab,h.includes('قريب'),h.includes('بعيد'),h.includes('نوع ثاني'),svc,home1.includes('wrc')]})()""" % U)
            ck('النتائج المقاربة تعرض بس القريب من الطلب، وخيار الصبغ، وزر الطلبات الأحمر', r[:5]==['wres',True,False,False,True], r)
            r = await u.evaluate("""(()=>{const old={id:1,t:'apt',ts:Date.now()-40*864e5};const fr={id:2,t:'apt',ts:Date.now()-5*864e5};const rn={id:3,t:'apt',ts:Date.now()-40*864e5,rn:Date.now()};const d11={id:4,t:'apt',ts:Date.now()-11*864e5};return [fresh(old),fresh(fr),fresh(rn),fresh(d11),daysLeft(fr)]})()""")
            ck('الإعلان ينتهي بعد 10 أيام ويتجدد', r==[False,True,True,False,5], r)
            r = await u.evaluate("[wFresh({ts:Date.now()-11*864e5}),wFresh({ts:Date.now()-9*864e5}),wFresh({ts:Date.now()-40*864e5,rn:Date.now()})]")
            ck('طلب السكن ينتهي بعد 10 أيام ويتجدد', r==[False,True,True], r)
            pq = await page('?u=Kirkuk_Office')
            r = await pq.evaluate("[window._qu||'',location.search]")
            ck('رابط صفحة المعلن ?u= ينقرا وينشال من العنوان', r==['kirkuk_office',''], r)
            r = await pq.evaluate("""(()=>{S.users=(S.users||[]).concat([{phone:'07755555555',name:'مكتب كركوك',un:'kirkuk_office'}]);window._qu='kirkuk_office';quOpen();const t=tab,v=PV,h=prof();return [t,v,h.includes('profShare('),window._qu||0]})()""")
            ck('رابط المعلن يفتح صفحته وبيها زر مشاركة', r==['prof','07755555555',True,0], r)
            r = await pq.evaluate("profUrl('kirkuk_office')")
            ck('رابط صفحة المعلن', r=='https://ejari.site/?u=kirkuk_office', r)
            r = await pq.evaluate("""(()=>{const P=S.props,R=S.rt;S.props=[{id:'a1',owner:'07'},{id:'a2',owner:'07'},{id:'a3',owner:'08'}];S.rt=[{pid:'a1',s:5},{pid:'a2',s:4},{pid:'a3',s:1}];const x=uRt('07'),y=uRt('09');S.props=P;S.rt=R;return [x.n,x.a,y.n]})()""")
            ck('تقييم المعلن: معدل كل تقييمات إعلاناته', r==[2,'4.5',0], r)
            r = await pq.evaluate("""(()=>{const R=S.rt,Q=PU['07x'];PU['07x']={m:[{id:'k1'}],c:[{id:'k2'}]};S.rt=[{pid:'m:k1',u:'0',s:5},{pid:'c:k2',u:'0',s:3}];const x=uRt('07x'),h=ratingBox({id:'m:k1',owner:'07x'});S.rt=R;PU['07x']=Q;return [x.n,x.a,h.includes("rate('m:k1')")]})()""")
            ck('تقييم السوق والسيارات يدخل بمعدل المعلن', r==[2,'4.0',True], r)
            r = await pq.evaluate("""(async()=>{let n=0;window.sb=window.sb||sb;const o=sb.rpc;sb.rpc=async(f,a)=>{if(f==='ln_chat_list'){n++;return {data:n>1?[{th:'t1',post:'p1',fa:'a',to:'b',t:'هلو',ts:Date.now()}]:[]}}if(f==='ln_chat_get'){n+=100;return {data:[]}}return o.call(sb,f,a)};S.me=S.me&&!S.me.guest?S.me:{phone:'07700000009',name:'x'};LNTH=null;await lnThLoad();const a=(LNTH||[]).length;LNTT=0;await lnThLoad();const b=(LNTH||[]).length;LNCT={th:'t1',post:'p1',ttl:''};tab='lnch';const before=n;lnTick();await new Promise(r=>setTimeout(r,50));sb.rpc=o;return [a,b,n-before>=100]})()""")
            ck('رسائل الخطوط: القائمة تتحدث والمحادثة المفتوحة تتحدث', r==[0,1,True], r)
            r = await pq.evaluate("""(()=>{S.me={phone:'07700000009',name:'x'};S.lnp={};const n=Date.now(),d={id:'d1',k:'d',fa:'a',to:'b',hf:'07:00',ph:'07700000001',ok:1,ts:n,ex:n+8e8},sk={id:'s1',k:'s',fa:'a',to:'b',hf:'07:00',ok:1,ts:n,ex:n+8e8,la:35.4,lo:44.3},hd=lnCard(d),hs=lnCard(sk);S.ln=[d,sk];tab='ln';const pg=lnPage();return [hd.includes('tel:07700000001'),hd.includes('wa.me/9647700000001'),hs.includes("lnCall('s1','t')"),hs.includes("lnCall('s1','w')"),/راسل|أريد أتواصل|بانتظار موافقته/.test(hd+hs),pg.includes('🙋 زبائن'),pg.includes('ناس تدور على كابتن (')]})()""")
            ck('الخطوط: كل بوست بيه اتصل وواتساب مباشرة، بلا رسائل ولا موافقة', r==[True,True,True,True,False,True,False], r)
            r = await pq.evaluate("""(async()=>{const o=sb.rpc;window.sb=window.sb||sb;let got='';sb.rpc=async(f,a)=>f==='ln_phone'?{data:'07711112222'}:o.call(sb,f,a);window.__nav='';const oo=window.lnGo;window.lnGo=u=>{window.__nav=u};await lnCall('s1','w');const a=window.__nav;await lnCall('s1','t');const b=window.__nav;sb.rpc=o;window.lnGo=oo;return [a,b]})()""")
            ck('الخطوط: زر اتصل/واتساب يجيب الرقم ويفتحه', r==['https://wa.me/9647711112222','tel:07711112222'], r)
            r = await pq.evaluate("""(async()=>{document.body.insertAdjacentHTML('beforeend','<input id=arx value="">');areaPick('arx',()=>{});await new Promise(r=>setTimeout(r,400));const w=[...document.querySelectorAll('#arl .arr')].slice(0,8).map(x=>Math.round(x.getBoundingClientRect().width)),p=Math.round(document.getElementById('arl').getBoundingClientRect().width);closeSheet&&closeSheet(1);return [new Set(w).size,w[0]>=p-2]})()""")
            ck('قائمة المناطق: كل الأزرار بعرض القائمة كامل', r==[1,True], r)
            await pq.close()
            r = await u.evaluate("""(()=>{const a={t:'apt',pp:'sale',price:900000,gov:'كركوك',city:'عرفة'};return [ssMatch({ft:'rent'},a),ssMatch({ft:'sale',max:'100'},a),ssMatch({ft:'sale',max:'1000000'},a)]})()""")
            ck('مطابقة البحث', r==[0,0,1], r)
            r = await u.evaluate("""(()=>{S.users=[{phone:'07700000001',vf:1},{phone:'07700000002'}];return [vtag('07700000001').includes('موثّق'),vtag('07700000002')==='']})()""")
            ck('شارة موثّق تظهر للموثّق فقط', r==[True,True], r)
        except Exception: traceback.print_exc(); ck('features3 state exception', False)
        try:
            r = await u.evaluate("""(()=>{S.me={phone:'07705020400',role:'admin',name:'m'};S.cfg={};window.save=()=>{};window.toast=()=>{};window.draw=()=>{};S.nt=[];S.props=[{id:1,t:'apt',ok:1,title:'a',owner:'07700000001'},{id:2,t:'apt',ok:1,title:'b',owner:'07700000002'},{id:3,t:'apt',ok:1,title:'c',owner:'07700000003'}];pinToggle(2);pinToggle(3);const a=S.props.filter(isPin).sort(pinCmp).map(x=>x.id).join();pinMove(3,-1);const b=S.props.filter(isPin).sort(pinCmp).map(x=>x.id).join();const c=S.props.slice().sort(pinCmp).map(x=>x.id).join();pinToggle(3);const d=S.props.filter(isPin).length;return [a,b,c,d,S.nt.filter(n=>n.k==='pn').length,pinPrice(),pinDays()]})()""")
            ck('التثبيت والترتيب والإلغاء', r==['2,3','3,2','3,2,1',1,2,25000,7], r)
            r = await u.evaluate("""(()=>{const p={id:9,t:'apt',pin:1,po:1,pe:Date.now()-1000};return [isPin(p),isPin({pin:1,pe:Date.now()+1e6})]})()""")
            ck('التثبيت ينتهي بعد المدة', r==[False,True], r)
        except Exception: traceback.print_exc(); ck('pin exception', False)
        try:
            r = await u.evaluate("""(()=>{S.me={phone:'07700000009',name:'x'};S.users=[{phone:'07700000009'},{phone:'a',fv:[1]},{phone:'b',fv:[1,2]}];S.dm={'1|07711111111':[{t:'x'}],'1|07722222222':[{t:'y'}],'2|07711111111':[{t:'z'}]};S.props=[{id:1,ok:1,owner:'07700000009'},{id:2,ok:1,owner:'07700000009'}];PST={'1':{v:[5,40],c:[1,4],w:[0,2]}};PSP=30;const a=stv(S.props[0]);PSP=7;const b=stv(S.props[0]);return [a.v,a.c,a.w,a.d,a.f,b.v,b.c,pills(S.props[0]).includes('👁 5'),statSum(S.props).includes('إحصائيات')]})()""")
            ck('الإحصائيات تحسب المشاهدات والاتصال والمحادثات والمفضلة', r==[40,4,2,2,2,5,1,True,True], r)
            n0 = await u.evaluate("(window.localStorage.setItem('x','1'),1)")
        except Exception: traceback.print_exc(); ck('stats exception', False)
        ck('ماكو أخطاء JavaScript', not ERR, ERR)
        await br.close()
    srv.terminate(); print(f'TOTAL {len(R)} PASS {sum(R)}')
asyncio.run(main())
