"""Grocery (groc) inside the delivery engine: store grid, cart limits, sold-out items, product editor."""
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
            # --- Task 2: customer store screens ---
            await ev("""pull=async()=>0;window.__c=[];window.ask=()=>Promise.resolve(true);schedPush=()=>{};
              S.me={phone:'07755555555',name:'زبون',role:'user'};S.cfg={dlv:1};DLK='groc';DLA='القلعة';DLSH=1;DLN='';DLCID='';DLC=[];
              const prods=[{k:'groc',n:'خبز صمون',p:500,u:'ربطة',img:'https://media.ejari.site/u/a.webp',ic:'bread',off:0},
                           {k:'groc',n:'حليب',p:1500,u:'علبة',img:'',ic:'milk',off:0},
                           {k:'groc',n:'طماطم',p:2000,u:'كيلو',img:'',ic:'veg',off:1}];
              for(let i=3;i<35;i++)prods.push({k:'groc',n:'منتج '+i,p:100+i,u:'حبة',img:'',ic:'other',off:0});
              S.dlp=[{id:'07788880001',n:'بقالة النور',ks:['groc'],ar:['القلعة'],ok:1,on:1,h24:1,fee:1000,rt:{n:0,s:0},pr:prods},
                     {id:'07788880002',n:'مياه الصفاء',ks:['water'],ar:['القلعة'],ok:1,on:1,h24:1,fee:500,rt:{n:0,s:0},pr:Array.from({length:12},(_,i)=>({k:'water',n:'ماء '+i,p:1000,u:'جالون'}))}];
              S.dlo=[];sb={rpc:async(n,a)=>{__c.push([n,a]);await new Promise(r=>setTimeout(r,60));return window.__fail?{data:null,error:{message:window.__fail}}:{data:'oid1',error:null}}};0""")
            ck('الخيارات: مسواك يظهر بجنب الماء والغاز', await ev("(()=>{DLK='';tab='dlv';DLSH=0;draw();return !!DLKS.groc&&DLKS.groc[0].includes('مسواك')&&document.getElementById('app').innerText.includes('مسواك')})()"))
            await ev("DLK='groc';DLSH=1;tab='dlv';draw();dlvOpenP('07788880001')")
            ck('المتجر: شبكة منتجات بصورة وأيقونة', await ev("(()=>{const g=document.querySelector('#app .gg');return !!g&&!!g.querySelector('img[src=\"https://media.ejari.site/u/a.webp\"]')&&g.innerText.includes('🥛')&&g.innerText.includes('خبز صمون')})()"))
            ck('المنتج النافد: كلمة نافد وبدون أزرار كمية', await ev("(()=>{const c=[...document.querySelectorAll('#app .gi')].find(x=>x.innerText.includes('طماطم'));return !!c&&c.innerText.includes('نافد')&&!c.querySelector('button')})()"))
            await ev("dlvQ(0,1);dlvQ(0,1);dlvQ(1,1);dlvQ(2,1)")
            ck('الكمية: تزيد ولا تزيد النافد', await ev("JSON.stringify(DLC)===JSON.stringify([{i:0,q:2},{i:1,q:1}])"))
            ck('المجموع: 2×500 + 1500 + توصيل 1000 = 3500', await ev("dlvTotal(S.dlp[0],DLC).tot===3500&&document.getElementById('dlvb').innerText.includes(iqd(3500))"))
            ck('dlvTotal يتجاهل النافد', await ev("dlvTotal(S.dlp[0],[{i:2,q:5},{i:1,q:1}]).sub===1500"))
            await ev("DLC=[];for(let i=3;i<35;i++)dlvQ(i,1);0")
            ck('حد الأصناف 30 للبقالة', await ev("DLC.length===30&&(document.querySelector('.tst')||{}).textContent.includes('الحد')"))
            await ev("DLC=[];DLK='water';DLP='07788880002';draw();for(let i=0;i<12;i++)dlvQ(i,1);0")
            ck('حد الأصناف 10 للماء', await ev("DLC.length===10"))
            await ev("DLK='groc';DLP='07788880001';DLC=[{i:0,q:2},{i:1,q:1}];DLCID='';draw();window.__c.length=0;dlvSend()");await u.wait_for_timeout(350)
            ck('الإرسال: dlv_order بالفهارس والكميات', await ev("(()=>{const c=__c.find(x=>x[0]==='dlv_order');return !!c&&c[1].p_prov==='07788880001'&&JSON.stringify(c[1].p_items)===JSON.stringify([{i:0,q:2},{i:1,q:1}])})()"))
            ck('رسالة خطأ المنتج النافد بالعربي', await ev("dlvErr({message:'item_unavailable'}).includes('نافد')"))
            # --- Task 3: product editor for the store owner ---
            await ev("""window.__c.length=0;window.__fail=0;DLRG=null;SNAP.dlv_providers=[];
              S.me={phone:'07788880009',name:'صاحب بقالة',role:'user'};
              S.dlp=[{id:'07788880009',u:'07788880009',n:'بقالة الأمل',ks:['groc'],ar:['القلعة'],ok:1,pd:0,rj:0,rr:'',on:1,h24:1,fee:0,wa:'07788880009',la:null,lo:null,rt:{n:0,s:0},jobs:0,
                pr:[{k:'groc',n:'خبز',p:500,u:'ربطة',img:'',ic:'bread',off:0}]}];
              tab='dlvr';draw();
              window.mkFile=async()=>{const c=document.createElement('canvas');c.width=300;c.height=200;c.getContext('2d').fillRect(0,0,300,200);const b=await new Promise(r=>c.toBlob(r,'image/png'));return new File([b],'a.png',{type:'image/png'})};0""")
            ck('المحرر: زر منتج جديد وقوالب البقالة وحقول الصورة والأيقونة ونافد', await ev("(()=>{const h=document.getElementById('app').innerHTML;return h.includes('dlvAddGroc()')&&h.includes(\"dlvTpl('groc',0)\")&&!!document.getElementById('dr_pf0')&&!!document.getElementById('dr_pi0')&&!!document.getElementById('dr_po0')&&document.getElementById('dr_pi0').value==='bread'})()"))
            await ev("dlvAddGroc()")
            ck('منتج جديد: صف فاضي بأيقونة أخرى', await ev("DLRG.pr.length===2&&DLRG.pr[1].k==='groc'&&DLRG.pr[1].ic==='other'&&DLRG.pr[1].off===0&&!!document.getElementById('dr_pn1')"))
            await ev("dlvTpl('groc',0)")
            ck('قالب المسواك: اسم ووحدة كيلو وأيقونة', await ev("(()=>{const x=DLRG.pr[2];return x.n==='مسواك'&&x.u==='كيلو'&&x.ic==='other'})()"))
            await ev("media=async()=>'https://media.ejari.site/07788880009/new.webp';(async()=>{const f=await mkFile();await dlvImg(1,{files:[f],value:'x'})})()");await u.wait_for_timeout(500)
            ck('رفع صورة: يحفظ الرابط بالمنتج', await ev("DLRG.pr[1].img==='https://media.ejari.site/07788880009/new.webp'&&!!document.querySelector('#app img[src=\"https://media.ejari.site/07788880009/new.webp\"]')"))
            await ev("media=async()=>{throw new Error('net')};(async()=>{const f=await mkFile();await dlvImg(2,{files:[f],value:'x'})})()");await u.wait_for_timeout(500)
            ck('فشل رفع الصورة: رسالة عربية والمنتج يبقى بأيقونته', await ev("DLRG.pr[2].img===''&&DLRG.pr[2].ic==='other'&&(document.querySelector('.tst')||{}).textContent.includes('الصورة')"))
            await ev("document.getElementById('dr_pn1').value='رز';document.getElementById('dr_pp1').value='3000';document.getElementById('dr_pi1').value='other';document.getElementById('dr_po1').checked=true;document.getElementById('dr_pp0').value='600';document.getElementById('dr_pp2').value='1500';dlvSync()")
            ck('المزامنة: تقرأ الاسم والسعر والأيقونة ونافد', await ev("(()=>{const x=DLRG.pr[1];return x.n==='رز'&&x.p==='3000'&&x.ic==='other'&&x.off===1&&DLRG.pr[0].p==='600'})()"))
            await ev("dlvPSave()");await u.wait_for_timeout(300)
            ck('الحفظ: يحدّث المنتجات ويبقى المتجر معتمداً (تغيير الأسعار والمنتجات)', await ev("(()=>{const o=S.dlp[0];return o.ok===1&&o.pr.length===3&&o.pr[0].p===600&&o.pr[1].off===1&&o.pr[1].img.includes('new.webp')&&o.pr[2].ic==='other'})()"))
            await ev("DLRG=null;dlvDraft();DLRG.n='اسم جديد للمتجر';dlvPSave()");await u.wait_for_timeout(300)
            ck('تغيير اسم المتجر يرجّعه للمراجعة', await ev("S.dlp[0].ok===0&&S.dlp[0].pd===1"))
            await ev("S.dlp[0].ok=1;S.dlp[0].pd=0;DLRG=null;const d=dlvDraft();while(d.pr.length<60)d.pr.push({k:'groc',n:'م'+d.pr.length,p:'1',u:'',img:'',ic:'other',off:0});draw();dlvAddGroc()")
            ck('حد 60 منتج: يمنع الإضافة برسالة', await ev("DLRG.pr.length===60&&(document.querySelector('.tst')||{}).textContent.includes('60')"))
            # --- Task 4: admin sees the store products ---
            await ev("""S.me={phone:'07700000002',name:'مدير',role:'admin'};S.cfg={};SVV='d';DLT=Date.now();
              S.dlp=[{id:'07788880001',n:'بقالة النور',ks:['groc'],ar:['القلعة'],ok:0,pd:1,rj:0,on:0,fee:0,ts:5,
                pr:Array.from({length:9},(_,i)=>({k:'groc',n:'م'+i,p:100,u:'',img:i===0?'https://media.ejari.site/u/a.webp':'',ic:i===1?'milk':'other',off:0}))},
                {id:'07788880002',n:'مياه',ks:['water'],ar:['القلعة'],ok:0,pd:1,rj:0,on:0,fee:0,ts:4,pr:[{k:'water',n:'جالون',p:1000,u:''}]}];0""")
            ck('الأدمن: صور مصغرة لمنتجات البقالة (حتى 6) ولا شي للماء', await ev("(()=>{const h=dlvAdm();const parts=h.split('class=\"card\"');const g=parts.find(x=>x.includes('بقالة النور'))||'',w=parts.find(x=>x.includes('مياه'))||'';return g.includes('https://media.ejari.site/u/a.webp')&&g.includes('🥛')&&(g.match(/data-th/g)||[]).length===6&&!w.includes('data-th')&&g.includes('9 منتج')})()"))
        except Exception:
            ck('سيناريو البقالة', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
