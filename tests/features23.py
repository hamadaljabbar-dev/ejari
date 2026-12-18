"""Kerosene (oil) inside the delivery engine: seller type, roaming schedule for today, ranking and card."""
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
              S.me={phone:'07788880002',name:'بائع',role:'user'};S.cfg={dlv:1};DLK='oil';DLA='القلعة';DLSH=1;DLRG=null;SNAP.dlv_providers=[];
              window.TD=dlvDate(new Date());0""")
            ck('نفط: خيار وقوالب', await ev("!!DLKS.oil&&DLKS.oil[0]==='نفط أبيض'&&DLTP.oil.length===3&&DLTP.oil.every(t=>t.length>=2)"))
            ck('dlvDate: صيغة YYYY-MM-DD محلية', await ev("dlvDate(new Date(2026,11,5))==='2026-12-05'"))
            ck('dlvToday: اليوم والمنطقة', await ev("(()=>{const p={sch:{d:TD,hf:'09:00',ht:'14:00',ar:['القلعة']}};const n=new Date();return !!dlvToday(p,'القلعة',n)&&!dlvToday(p,'عرفة',n)&&!dlvToday({sch:{d:'2001-01-01',hf:'09:00',ht:'14:00',ar:['القلعة']}},'القلعة',n)&&!dlvToday({},'القلعة',n)&&!!dlvToday(p,'',n)})()"))
            await ev("""S.dlp=[{id:'a',n:'محطة الأمل',ks:['oil'],ty:'st',ar:['القلعة'],ok:1,on:1,h24:1,fee:0,rt:{n:2,s:12},pr:[{k:'oil',n:'نفط',p:1500,u:'لتر'}],sch:null},
              {id:'b',n:'فريق الشمال',ks:['oil'],ty:'tm',ar:['القلعة'],ok:1,on:1,h24:1,fee:0,rt:{n:0,s:0},pr:[{k:'oil',n:'نفط',p:1600,u:'لتر'}],sch:{d:TD,hf:'09:00',ht:'14:00',ar:['القلعة']}},
              {id:'c',n:'أبو علي',ks:['oil'],ty:'ps',ar:['القلعة'],ok:1,on:1,h24:1,fee:0,rt:{n:1,s:5},pr:[{k:'oil',n:'نفط',p:1400,u:'لتر'}],sch:{d:'2001-01-01',hf:'09:00',ht:'14:00',ar:['القلعة']}}];0""")
            ck('dlvRank: الجوال اليوم بالمنطقة أولاً', await ev("dlvRank(S.dlp,'القلعة').map(p=>p.id).join()==='b,a,c'"))
            await ev("tab='dlv';DLSH=1;draw()")
            ck('البطاقة: شارة نوع البائع وسطر اليوم بمنطقتك بالكلام', await ev("(()=>{const t=document.getElementById('app').innerText;return t.includes('محطة')&&t.includes('فريق جوال')&&t.includes('بائع فرد')&&t.includes('اليوم بمنطقتك')&&t.includes('9 الصبح')&&t.includes('2 الظهر')&&(t.match(/اليوم بمنطقتك/g)||[]).length===1})()"), await ev("document.getElementById('app').innerText.slice(0,500)"))
            # provider form
            await ev("""S.dlp=[{id:'07788880002',u:'07788880002',n:'فريق النفط',ks:['water'],ty:'',ar:['القلعة','عرفة'],ok:1,pd:0,rj:0,rr:'',on:1,h24:1,fee:0,wa:'07788880002',rt:{n:0,s:0},jobs:0,pr:[{k:'water',n:'جالون',p:1000,u:'جالون'}],sch:null}];DLRG=null;tab='dlvr';draw()""")
            ck('النموذج بدون نفط: لا نوع بائع ولا جدول', await ev("!document.getElementById('dr_ty')&&!document.getElementById('dr_sch')"))
            await ev("dlvKind('oil')")
            ck('بعد اختيار نفط: نوع البائع وجدول اليوم وقوالب النفط', await ev("(()=>{const h=document.getElementById('app').innerHTML;return !!document.getElementById('dr_ty')&&!!document.getElementById('dr_sch')&&h.includes(\"dlvTpl('oil',0)\")})()"))
            await ev("dlvTpl('oil',0);document.getElementById('dr_pp1').value='1500';dlvSync();dlvPSave()");await u.wait_for_timeout(250)
            ck('بدون اختيار نوع البائع: يرفض', await ev("(document.querySelector('.tst')||{}).textContent.includes('نوع البائع')&&!S.dlp[0].ty"))
            await ev("document.getElementById('dr_ty').value='tm';document.getElementById('dr_sch').checked=true;dlvSync();draw()")
            ck('جدول اليوم: ساعات ومناطق التغطية', await ev("!!document.getElementById('dr_sf')&&!!document.getElementById('dr_se')&&document.getElementById('app').innerHTML.includes(\"dlvSchA('القلعة')\")"))
            await ev("dlvSchA('القلعة');dlvSchA('عرفة');dlvSchA('عرفة')")
            ck('مناطق الجدول: تبديل', await ev("JSON.stringify(DLRG.sch.ar)==='[\"القلعة\"]'"))
            await ev("document.getElementById('dr_sf').value='09:00';document.getElementById('dr_se').value='14:00';dlvSync();dlvPSave()");await u.wait_for_timeout(300)
            ck('الحفظ: النوع والجدول بتاريخ اليوم', await ev("(()=>{const o=S.dlp[0];return o.ty==='tm'&&o.sch&&o.sch.d===TD&&o.sch.hf==='09:00'&&o.sch.ht==='14:00'&&JSON.stringify(o.sch.ar)==='[\"القلعة\"]'&&o.pr.some(x=>x.k==='oil')})()"))
            ck('تغيير النوع وإضافة المنتجات أول مرة يرجّع للمراجعة (kind جديد)', await ev("S.dlp[0].ok===0&&S.dlp[0].pd===1"))
            await ev("S.dlp[0].ok=1;S.dlp[0].pd=0;DLRG=null;dlvDraft();DLRG.sch.on=false;dlvPSave()");await u.wait_for_timeout(250)
            ck('إلغاء جدول اليوم: لا يرجّع للمراجعة ويصير فاضي', await ev("S.dlp[0].ok===1&&!S.dlp[0].sch"))
            await ev("DLRG=null;dlvDraft();DLRG.ty='ps';dlvPSave()");await u.wait_for_timeout(250)
            ck('تغيير نوع البائع يرجّع للمراجعة', await ev("S.dlp[0].ok===0&&S.dlp[0].ty==='ps'"))
        except Exception:
            ck('سيناريو النفط', False, traceback.format_exc()[-600:])
        ck('ما في أخطاء JS', not ERR, ERR[:3])
        await br.close()
    srv.terminate()
    print(f'{sum(R)}/{len(R)}')
    sys.exit(0 if all(R) else 1)
asyncio.run(main())
