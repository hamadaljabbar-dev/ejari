"""New home screen (homeX) and the classic toggle"""
import os, subprocess, sys, time, traceback, asyncio, shutil
from playwright.async_api import async_playwright
DIST=sys.argv[1]; PORT=sys.argv[2]; B=f'http://127.0.0.1:{PORT}/'
D=os.path.dirname(os.path.abspath(__file__))
MOCK=open(D+'/../tools/mock_supabase.js',encoding='utf-8').read()+'\n'+open(D+'/mock_ext.js',encoding='utf-8').read()
PDFLIB=''
R=[];ERR=[]
def ck(n,ok,d=''):
    R.append(bool(ok));print(('PASS ' if ok else 'FAIL ')+n+(f' -- {d}' if d and not ok else ''),flush=True)
async def main():
    srv=subprocess.Popen(['python3','-m','http.server',PORT,'--bind','127.0.0.1'],cwd=DIST,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);time.sleep(1)
    async with async_playwright() as p:
        br=await p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
        ctx=await br.new_context(viewport={'width':390,'height':844},service_workers='block',accept_downloads=True)
        async def rsb(r):
            u=r.request.url
            if 'pdf-lib' in u: await r.fulfill(status=200,content_type='application/javascript',body=PDFLIB)
            elif 'supabase' in u: await r.fulfill(status=200,content_type='application/javascript',body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb);await ctx.route('**/fonts.g*/**',lambda r:r.abort());await ctx.route('**/unpkg.com/**',lambda r:r.abort())
        ctx.set_default_timeout(8000)
        u=await ctx.new_page();u.on('pageerror',lambda e:ERR.append(str(e)))
        await u.goto(B);await u.wait_for_timeout(900)
        await u.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await u.reload();await u.wait_for_timeout(1000)
        W=lambda ms=500:u.wait_for_timeout(ms)
        try:
            await u.evaluate("""(()=>{window.pull=async()=>0;window.pullSoon=()=>{};window.pullAll=async()=>{};S.me={phone:'07799999999',role:'user',name:'أحمد علي'};S.wt=[];const mk=(id,t,x)=>Object.assign({id,t,st:'a',title:'عقار '+id,gov:'كركوك',city:'عرفة',price:300000,phone:'07700000001',owner:'07700000001',ok:1,pd:0,rj:0,ts:Date.now(),rn:Date.now(),pp:'rent'},x||{});
              S.props=[mk(1,'house'),mk(2,'apt'),mk(3,'apt',{pin:1,pe:Date.now()+864e5,title:'شقة مميزة'}),mk(4,'shop'),mk(5,'house',{pp:'sale',title:'بيت للبيع'})];F.g='كركوك';F.c='';F.t='';F.q='';F.max='';S.hv=0;tab='home';detail=null;draw()})()""");await W(600)
            t=await u.evaluate("document.querySelector('#app').innerText")
            ck('الواجهة الجديدة افتراضية: ترحيب باسم المستخدم + الموقع + البحث', await u.evaluate("!!document.querySelector('.hx .hxh input')") and 'هلا أحمد' in t and 'كركوك' in t, t[:200])
            ck('مربعات بيوت وشقق بالعدد الصحيح', await u.evaluate("(()=>{const b=[...document.querySelectorAll('.hxg button')].map(x=>x.textContent);return b[0].includes('بيوت')&&b[0].includes('1 ')&&b[1].includes('شقق')&&b[1].includes('2 ')})()"), await u.evaluate("[...document.querySelectorAll('.hxg button')].map(x=>x.innerText).join('|')"))
            ck('للإيجار افتراضي + 6 أنواع ثانية + خدمتين', await u.evaluate("F.pp==='rent'&&document.querySelectorAll('.hxm button.on').length==1&&document.querySelectorAll('.hxc button').length==6&&document.querySelectorAll('.hxv button').length==2&&document.querySelector('.hxc').innerText.includes('مشتملات')&&document.querySelector('.hxc').innerText.includes('مخازن')&&document.querySelector('.hxc').innerText.includes('مزارع')"))
            ck('شريط المميز يعرض الإعلان المثبت', await u.evaluate("document.querySelectorAll('.hxf button').length==1&&document.querySelector('.hxf').innerText.includes('شقة مميزة')"))
            await u.evaluate("document.querySelectorAll('.hxg button')[1].click()");await W(400)
            ck('كبسة شقق تفلتر القائمة وتعلّم المربع', await u.evaluate("F.t==='apt'&&document.querySelectorAll('#list .card').length==2&&document.querySelectorAll('.hxg button')[1].classList.contains('sel')&&$('lh').textContent.includes('شقق')"), await u.evaluate("[F.t,document.querySelectorAll('#list .card').length,$('lh')&&$('lh').textContent].join('|')"))
            ck('المميز ينخفي وقت الفلترة + زر مسح الفلتر', await u.evaluate("!document.querySelector('.hxf')&&document.querySelector('.hxt button')&&document.querySelector('.hxt button').innerText.includes('مسح')"))
            await u.evaluate("document.querySelectorAll('.hxg button')[1].click()");await W(400)
            ck('كبسة ثانية تلغي الفلتر (يبقى الإيجار بس)', await u.evaluate("F.t===''&&document.querySelectorAll('#list .card').length==4"))
            await u.evaluate("document.querySelectorAll('.hxm button')[1].click()");await W(400)
            ck('تبويب للبيع يعرض البيع بس وأنواعه (أراضي)', await u.evaluate("F.pp==='sale'&&document.querySelectorAll('#list .card').length==1&&document.querySelector('.hxc').innerText.includes('أراضي')&&$('lh').textContent.includes('للبيع')"))
            await u.evaluate("document.querySelectorAll('.hxm button')[0].click()");await W(400)
            await u.fill('.hxh input','شقة مميزة');await W(400)
            ck('البحث يفلتر وانت تكتب', await u.evaluate("document.querySelectorAll('#list .card').length==1"))
            await u.evaluate("F.q='';draw()");await W(300)
            b1=await u.evaluate("document.querySelector('.hxb .t').innerText")
            await u.evaluate("document.querySelectorAll('.hxd button')[1].click()");await W(300)
            b2=await u.evaluate("document.querySelector('.hxb .t').innerText")
            ck('نقاط البانر تبدّل الشريحة', b1!=b2 and 'ثبّت' in b2, b1+' | '+b2)
            await u.evaluate("document.querySelector('.hxf button').click()");await W(500)
            ck('كبسة الإعلان المميز تفتح صفحته', await u.evaluate("detail==3"))
            await u.evaluate("detail=null;S.wt=[{id:'1795000000001',u:'07711111111',g:'كركوك',t:'house',ok:1,pd:0,rj:0,ts:Date.now()}];draw()");await W(400)
            ck('عداد أحمر على طلبات السكن', await u.evaluate("(document.querySelectorAll('.hxv button')[0].querySelector('em')||{}).textContent==='1'"))
            await u.evaluate("document.querySelectorAll('.hxv button')[0].click()");await W(400)
            ck('مربع طلبات السكن يفتح صفحتها', await u.evaluate("tab==='wants'"))
            await u.evaluate("tab='set';draw()");await W(400)
            await u.evaluate("[...document.querySelectorAll('.mr')].find(x=>x.innerText.includes('الواجهة الكلاسيكية')).click()");await W(300)
            await u.evaluate("tab='home';draw()");await W(400)
            ck('مفتاح الواجهة الكلاسيكية يرجّع التصميم القديم', await u.evaluate("S.hv===1&&!document.querySelector('.hx')&&!!document.querySelector('#chips')"))
            ck('الاختيار ينحفظ', await u.evaluate("JSON.parse(localStorage.getItem('ejari5_pref')).hv===1"))
            await u.evaluate("S.hv=0;save();draw()");await W(300)
            ck('رجوع للجديدة', await u.evaluate("!!document.querySelector('.hx')"))
            await u.evaluate("S.me={phone:'g_x',name:'ضيف',guest:1,role:'guest'};draw()");await W(300)
            ck('الضيف يشوف «هلا بيك»', 'هلا بيك' in await u.evaluate("document.querySelector('.hxh').innerText"))
        except Exception:
            traceback.print_exc();ck('exception',0)
        try:
            r=await u.evaluate("""(()=>{window.pull=async()=>0;const n=Date.now(),mk=i=>({id:900+i,t:'house',pp:'rent',gov:'كركوك',city:'عرفة',price:200000,ok:1,pd:0,st:'a',owner:'077'+i,phone:'0770000000'+i,title:'ريل '+i,vid:'data:video/mp4;base64,AAAA',ts:n});
              S.props=[mk(1),mk(2),mk(3)];S.users=[];localStorage.ejari_rvh=1;tab='reels';detail=null;draw();
              const rl=document.querySelector('.rl'),all=document.querySelectorAll('.rv').length,inside=rl?rl.querySelectorAll(':scope > .rv').length:0;
              return [all,inside,rl.scrollHeight>rl.clientHeight]})()""")
            ck('الريلز: كل الريلات داخل الحاوية القابلة للتمرير (حتى تنتقل بينها)', r==[3,3,True], r)
        except Exception: traceback.print_exc(); ck('reels exception', False)
        try:
            await u.evaluate("localStorage.removeItem('ejari_rvh');tab='home';detail=null;NP=0;F.t='';draw()");await W(500)
            ok0 = await u.evaluate("HARM===0&&!hDeep()")
            ck('رجوع النظام: بالرئيسية ما يكون حارس بالسجل (الخروج طبيعي)', ok0)
            L0 = await u.evaluate("history.length")
            pid = await u.evaluate("S.props.find(p=>p.ok)&&S.props.find(p=>p.ok).id")
            await u.evaluate(f"detail={pid};draw()");await W(300)
            r = await u.evaluate("[HARM,history.length,history.state&&history.state.ej]")
            ck('فتح إعلان يضيف حارس واحد بالسجل', r[0]==1 and r[1]<=L0+1 and r[2]==1, [L0,r])
            await u.go_back();await W(500)
            r = await u.evaluate("[detail===null,tab,HARM,location.protocol,typeof S]")
            ck('الرجوع من تفاصيل الإعلان يرجّع للرئيسية ويبقى التطبيق مفتوح', r==[True,'home',0,'http:','object'], r)
            await u.evaluate("sheet('gov')");await W(700)
            ck('فتح نافذة يضيف حارس', await u.evaluate("HARM===1"))
            await u.go_back();await W(700)
            r = await u.evaluate("[!document.querySelector('#sht'),tab,HARM]")
            ck('الرجوع يغلق النافذة بدون تغيير الصفحة', r==[True,'home',0], r)
            await u.evaluate("go('fav')");await W(300)
            await u.evaluate(f"detail={pid};draw()");await W(300)
            await u.go_back();await W(500)
            r1 = await u.evaluate("[detail===null,tab,HARM]")
            await u.go_back();await W(500)
            r2 = await u.evaluate("[detail===null,tab,HARM]")
            ck('الرجوع المتتالي: تفاصيل ← المفضلة ← الرئيسية', r1==[True,'fav',1] and r2==[True,'home',0], [r1,r2])
            await u.evaluate(f"detail={pid};draw()");await W(300)
            await u.evaluate("detail=null;draw()");await W(900)
            ck('الرجوع للرئيسية بأزرار التطبيق يشيل الحارس (ما يتراكم السجل)', await u.evaluate("HARM===0&&!hDeep()"))
        except Exception: traceback.print_exc(); ck('system back exception', False)
        try:
            await u.evaluate("""(()=>{S.props.push(Object.assign({},S.props[0],{id:911,title:'شقة فاخرة بالواسطي',t:'apt',city:'الواسطي',price:450000,size:120,pt:'f',pp:'rent'}),Object.assign({},S.props[0],{id:912,title:'بيت صغير',t:'house',price:150000,size:90,pt:'b',pp:'rent'}));tab='home';detail=null;NP=0;F.t='';F.q='';F.max=F.min=F.sz=F.pt=F.wa=F.el=F.sd='';F.pp='rent';draw()})()"""); await W(500)
            ids = lambda: u.evaluate("flt().map(p=>p.id).sort((a,b)=>a-b)")
            n0 = await u.evaluate("flt().length")
            await u.evaluate("fOpen()"); await W(500)
            await u.evaluate("fPr('max','200000',2)"); await W(200)
            r = await u.evaluate("[flt().every(p=>p.price<=200000),$('fcnt').textContent.includes('('+flt().length+')'),document.querySelector('.fqc button.on')&&document.querySelector('.fqc button.on').dataset.p]")
            ck('الفلاتر: سقف السعر يفلتر والعدّاد حي والاختيار يتعلّم', r == [True, True, '200000'], r)
            await u.evaluate("fPr('min','140000');fPr('max','')"); await W(200)
            ck('الفلاتر: حد أدنى للسعر', await u.evaluate("flt().every(p=>p.price>=140000)") and 912 in await ids() and 911 in await ids())
            await u.evaluate("fSet('sz','100')"); await W(200)
            ck('الفلاتر: حد أدنى للمساحة', await u.evaluate("flt().every(p=>(+p.size||0)>=100)") and 912 not in await ids())
            await u.evaluate("fSet('pt','f')"); await W(200)
            ck('الفلاتر: الناشر', await ids() == [911])
            await u.evaluate("fDone()"); await W(500)
            r = await u.evaluate("[...document.querySelectorAll('.fqx')].length")
            ck('شرائح الفلاتر الفعّالة تظهر مع زر مسح الكل', r >= 3, r)
            await u.evaluate("document.querySelector('.fqx').click()"); await W(300)
            ck('إزالة شريحة وحدة ترجّع النتائج', await u.evaluate("flt().length")>=1)
            await u.evaluate("fClrAll()"); await W(300)
            ck('مسح الكل يرجّع كل الإعلانات ويخفي الشرائح', await u.evaluate("flt().length")==n0 and await u.evaluate("!document.querySelector('.fqa')"))
            await u.evaluate("F.q='شقه';sgUpd();renderList()"); await W(300)
            ck('البحث يتجاهل الهمزة والتاء المربوطة (شقه = شقة)', 911 in await ids())
            r = await u.evaluate("[...document.querySelectorAll('#sgs button')].map(b=>b.textContent)")
            ck('اقتراحات البحث تظهر (نوع العقار)', any('شقة' in x for x in r), r)
            await u.evaluate("F.q='واسطي شقه';renderList()"); await W(200)
            ck('البحث بأكثر من كلمة (كلها لازم تطابق)', await ids() == [911])
            await u.evaluate("F.q='';renderList()")
        except Exception: traceback.print_exc(); ck('filters exception', False)
        try:
            r = await u.evaluate("""(()=>{S.me.phone='07799999999';const b=Object.assign({},S.props[0],{id:931,owner:S.me.phone,ok:1,pd:0,pin:1,pe:Date.now()+3*864e5,title:'مثبّت'}),c=Object.assign({},S.props[0],{id:932,owner:S.me.phone,ok:1,pd:0,pin:0,title:'عادي'});S.props.push(b,c);tab='mine';detail=null;NP=0;draw();
              const btns=[...document.querySelectorAll('.prp')].map(x=>x.textContent.trim());promoSheet(931);const s1=document.getElementById('sht').textContent;const dis=document.querySelectorAll('#sht .prx.off').length;closeSheet(1);promoSheet(932);const act=document.querySelectorAll('#sht .prx:not(.off)').length;closeSheet(1);return [btns.some(x=>x.includes('إدارة الترويج')),btns.some(x=>x.includes('روّج إعلانك')),s1.includes('التثبيت بأعلى الواجهة')&&s1.includes('الأكثر رواجاً'),dis,act]})()""")
            ck('الترويج: زر موحّد + نافذة خياري التثبيت والأكثر رواجاً (المفعّل معطّل)', r == [True, True, True, 1, 2], r)
        except Exception: traceback.print_exc(); ck('promo exception', False)
        try:
            r = await u.evaluate("""(()=>{const p={price:250000,size:120,t:'house',pp:'rent',ok:1,pd:0,gov:'كركوك',city:'عرفة'};const q=o=>Object.assign({ft:'',g:'',c:'',max:'',pt:'',wa:'',el:'',sd:''},o);
              return [ssMatch(q({}),p),ssMatch(q({min:'200000'}),p),!ssMatch(q({min:'300000'}),p),ssMatch(q({sz:'100'}),p),!ssMatch(q({sz:'150'}),p),ssMatch(q({min:'200000',sz:'100',max:'300000'}),p),ssName(q({min:'200000',sz:'100'}))]})()""")
            ck('البحث المحفوظ: أقل سعر وأقل مساحة (مطابقة + اسم البحث)', r[:6] == [1, 1, True, 1, True, 1] and 'أقل سعر' in r[6] and '100 م²' in r[6], r)
        except Exception: traceback.print_exc(); ck('saved search exception', False)
        try:
            await u.evaluate("EA.code='EJTEST1';detail=null;NP=0;tab='earn';draw()"); await u.wait_for_timeout(500)
            n0 = await u.evaluate("document.querySelectorAll('.scxc').length")
            bb = await u.evaluate("(()=>{const r=document.querySelector('.scxc').getBoundingClientRect();return [r.x,r.y,r.width,r.height]})()")
            await u.mouse.move(bb[0]+4, bb[1]+8); await u.mouse.down()
            for row in range(5):
                y = bb[1] + 8 + row * (bb[3] - 16) / 4
                await u.mouse.move(bb[0] + 4, y, steps=2); await u.mouse.move(bb[0] + bb[2] - 4, y, steps=14)
            await u.mouse.up(); await u.wait_for_timeout(500)
            r = await u.evaluate("[!!SCX.EJTEST1,document.querySelector('.scxc').classList.contains('scxd'),!document.querySelector('.scxb')]")
            await u.evaluate("draw()"); await u.wait_for_timeout(300)
            n1 = await u.evaluate("document.querySelectorAll('.scxc').length")
            ck('كود البرومو: يظهر مغطّى، الخدش يكشفه، وإعادة الرسم ما تعيد التغطية', n0 == 1 and r == [True, True, True] and n1 == 0, [n0, r, n1])
        except Exception: traceback.print_exc(); ck('scratch exception', False)
        try:
            await u.evaluate("S.cfg.hero='/icons/app-512.png';S.cfg.heroH='m';S.hv=1;detail=null;NP=0;tab='home';draw()"); await u.wait_for_timeout(500)
            r = await u.evaluate("(()=>{const h=document.querySelector('.hero'),b=document.querySelector('.hero .ib');if(!h||!b)return null;const H=h.getBoundingClientRect(),B=b.getBoundingClientRect(),c=getComputedStyle(b);return [c.position,Math.round(B.top-H.top),parseFloat(c.borderTopLeftRadius)>=10]})()")
            ck('زر «حول إيجاري» بزاوية البانر العلوية (مو أسفله ولا مربع)', r is not None and r[0] == 'absolute' and r[1] <= 20 and r[2], r)
        except Exception: traceback.print_exc(); ck('hero button exception', False)
        try:
            r = await u.evaluate("""(async()=>{const c=document.createElement('canvas');c.width=600;c.height=400;const x=c.getContext('2d');x.fillStyle='#2a7';x.fillRect(0,0,600,400);const f=await new Promise(r=>c.toBlob(r,'image/png'));const got=[];const old=window.media;window.media=async(s,fo,b)=>{const bm=await createImageBitmap(b);got.push([bm.width,bm.height,b.type,fo]);return 'https://ekwbasxspwqynfelyhkr.supabase.co/storage/v1/object/public/media/site/t'+got.length+'.png'};S.cfg.icons=null;let al='';const oa=window.alert;window.alert=m=>{al=m};await upIcon({files:[f]});window.media=old;window.alert=oa;const ic=S.cfg.icons;const ui=document.body.innerHTML.includes('upIcon');return {got,keys:ic&&Object.keys(ic).sort().join(','),al}})()""")
            ok = r['got'] == [[192, 192, 'image/png', 'site'], [512, 512, 'image/png', 'site'], [512, 512, 'image/png', 'site'], [180, 180, 'image/png', 'site']] and r['keys'] == 'a180,a192,a512,m512,v' and not r['al']
            ck('أيقونة التطبيق: ترفع 4 أحجام PNG صحيحة وتنحفظ بالإعدادات', ok, r)
        except Exception: traceback.print_exc(); ck('icon upload exception', False)
        try:
            res = []
            for fx, np_ in ((0, 0), (1, 0), (1, 1)):
                await u.evaluate(f"S.me={{phone:'07799999999',name:'أحمد',un:'ahmad',role:'user',nr:0}};S.nt=[{{k:'l',to:'07799999999',from:'07711111111',pid:2,ts:Date.now()-6e4}}];S.hv=0;S.theme='light';S.fx={fx};NP={np_};tab='home';detail=null;draw()"); await u.wait_for_timeout(500)
                res.append(await u.evaluate("""(()=>{const g=s=>{const e=document.querySelector(s);if(!e)return null;const c=getComputedStyle(e),r=e.getBoundingClientRect();return [Math.round(r.width),c.backgroundColor,e.getAttribute('aria-label')||'']};return {nxb:g('.nxb'),thm:g('.thm'),bell:g('.bell'),badge:!!document.querySelector('.bell i')}})()"""))
            await u.evaluate("NP=0;S.fx=0;draw()")
            sz = all(r[k] and r[k][0] in (32, 36, 38) for r in res for k in ('nxb', 'thm', 'bell'))
            yel = 'rgb(242, 204, 0)'
            ok = sz and res[0]['nxb'][1] != yel and res[1]['nxb'][1] == yel and res[2]['bell'][1] == yel and res[0]['bell'][1] != yel and res[0]['badge'] and res[0]['nxb'][2] and res[0]['thm'][2] and res[0]['bell'][2]
            ck('أزرار الشريط العلوي: أحجام موحدة، النيون والإشعارات يصفرّون عند التفعيل، وفيها aria-label', ok, res)
        except Exception: traceback.print_exc(); ck('topbar buttons exception', False)
        try:
            await u.evaluate("S.adv=['data:video/mp4;base64,AAAA'];EA={i:0};detail=null;NP=0;tab='earn';draw()"); await u.wait_for_timeout(500)
            r = await u.evaluate("""(()=>{const v=document.getElementById('av');if(!v)return null;const b=v.getBoundingClientRect(),p=document.querySelector('.avp'),m=document.getElementById('avm');const c=v.closest('.card').getBoundingClientRect();const before=v.muted;m&&m.click();return {ratio:+(b.height/b.width).toFixed(2),inside:b.right<=c.right+1&&b.left>=c.left-1,bar:!!p,before,after:v.muted}})()""")
            await u.evaluate("S.adv=[];EA={i:0};tab='home';draw()")
            ck('فيديو البرومو: طولي 9:16 داخل البطاقة، شريط تقدّم، وزر الصوت يشتغل', r is not None and abs(r['ratio'] - 16 / 9) < 0.06 and r['inside'] and r['bar'] and r['before'] is True and r['after'] is False, r)
        except Exception: traceback.print_exc(); ck('promo video exception', False)
        try:
            await u.set_viewport_size({'width': 360, 'height': 740})
            await u.evaluate("S.theme='light';S.hv=0;S.me={phone:'07799999999',name:'أحمد',un:'ahmad',role:'user'};detail=null;NP=0;tab='add';draw()"); await u.wait_for_timeout(700)
            await u.evaluate("document.querySelector('#gv').closest('.card').scrollIntoView({block:'start'});window.scrollBy(0,-110)"); await u.wait_for_timeout(400)
            await u.focus('#ci'); await u.wait_for_timeout(200)
            r = await u.evaluate("""(()=>{const g=document.querySelector('#gv').getBoundingClientRect(),ci=document.querySelector('#ci').getBoundingClientRect(),w=[...document.querySelectorAll('#azf .w')].map(x=>x.getBoundingClientRect()),f=document.querySelector('.fpb').getBoundingClientRect(),tb=document.querySelector('.tbar').getBoundingClientRect(),sh=getComputedStyle(document.querySelector('#ci')).boxShadow,az=document.querySelector('#azf .azs');return {gv:g.width,ci:ci.width,card:document.querySelector('#gv').closest('.card').getBoundingClientRect().width,tabs:w.map(x=>Math.round(x.width)),tabH:w.map(x=>Math.round(x.height)),gap:Math.abs(f.top-tb.bottom),mask:getComputedStyle(az).webkitMaskImage||getComputedStyle(az).maskImage,sh}})()""")
            ok = r['gv'] >= r['card'] - 40 and abs(r['gv'] - r['ci']) < 2 and len(r['tabs']) == 2 and r['tabs'][0] == r['tabs'][1] and r['tabH'][0] <= 46 and r['gap'] <= 4 and r['mask'] in ('none', '') and '0, 0, 0' not in r['sh'].split(' 0px')[0] and 'rgb(18, 18, 18)' not in r['sh']
            ck('قسم الموقع: حقول بعرض كامل، تبويبات متساوية بدون قناع، حلقة تركيز مو سوداء، وشريط الخطوات ملتصق', ok, r)
        except Exception: traceback.print_exc(); ck('location layout exception', False)
        try:
            r = await u.evaluate("""(async()=>{const m=document.querySelector('.lmap');if(!m)return null;const tt=document.getElementById('totop');const go=async y=>{scrollTo(0,y);await new Promise(r=>setTimeout(r,250));dispatchEvent(new Event('scroll'));await new Promise(r=>setTimeout(r,250))};const top=m.getBoundingClientRect().top+scrollY;await go(top+m.offsetHeight-(innerHeight-130));const over=tt.classList.contains('on');await go(0);await go(top+m.offsetHeight+30);const clear=tt.classList.contains('on');return {over,clear}})()""")
            ck('زر «للأعلى» يختفي لما الخريطة تمرّ بمكانه ويرجع بعدها', r is not None and r['over'] is False and r['clear'] is True, r)
        except Exception: traceback.print_exc(); ck('totop exception', False)
        ck('لا أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
asyncio.run(main())
