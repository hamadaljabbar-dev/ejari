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
        except Exception:
            ck('سيناريو البقالة', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
