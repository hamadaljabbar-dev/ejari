"""v3.9.63: publisher badge, water/electricity, deed type, electronic contracts"""
import os, subprocess, sys, time, traceback, asyncio, shutil
from playwright.async_api import async_playwright
DIST=sys.argv[1]; PORT=sys.argv[2]; B=f'http://127.0.0.1:{PORT}/'
D=os.path.dirname(os.path.abspath(__file__))
MOCK=open(D+'/../tools/mock_supabase.js',encoding='utf-8').read()+'\n'+open(D+'/mock_ext.js',encoding='utf-8').read()
PDFLIB=open(os.environ.get('PDFLIB_PATH','/tmp/ac/node_modules/pdf-lib/dist/pdf-lib.min.js'),encoding='utf-8').read()
R=[];ERR=[]
def ck(n,ok,d=''):
    R.append(bool(ok));print(('PASS ' if ok else 'FAIL ')+n+(f' -- {d}' if d and not ok else ''),flush=True)
# a tiny 1-page pdf
from pypdf import PdfWriter
w=PdfWriter();w.add_blank_page(width=595,height=842);w.write(os.path.join(DIST,'t.pdf'))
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
            # ---- listing form
            await u.evaluate("S.me={phone:'07799999999',role:'user',name:'مالك'};window.alert=m=>{window.__al=m};tab='add';detail=null;draw()");await W(600)
            ck('حقل نوع الناشر موجود', await u.evaluate("!!$('pt')&&$('pt').options.length==4"))
            ck('للإيجار: الماء والكهرباء ظاهرة والسند مخفي', await u.evaluate("$('rentx').style.display=='block'&&$('salex').style.display=='none'"))
            await u.evaluate("$('pp').value='sale';ppx()")
            ck('للبيع: السند ظاهر والماء مخفي', await u.evaluate("$('salex').style.display=='block'&&$('rentx').style.display=='none'"))
            await u.evaluate("$('ti').value='بيت للبيع';$('pr').value='100000';$('pn').value='07711111111';$('sd').value='z';window.__al=''")
            ck('ما ينشر بدون اختيار الصفة', await u.evaluate("rd0()===null&&document.querySelector('.tst')&&document.querySelector('.tst').textContent.includes('مالك')&&document.getElementById('ptk').classList.contains('bad')"))
            await u.evaluate("$('pt').value='b'")
            ck('rd0 يحفظ الحقول (بيع)', await u.evaluate("(()=>{const p=rd0();return p&&p.pt==='b'&&p.sd==='z'&&p.wa===''&&p.el===''})()"))
            await u.evaluate("$('pp').value='rent';ppx();$('wa').value='t';$('el').value='o'")
            ck('rd0 يحفظ الحقول (إيجار)', await u.evaluate("(()=>{const p=rd0();return p&&p.pt==='b'&&p.wa==='t'&&p.el==='o'&&p.sd===''})()"))
            # ---- card/detail/filter
            await u.evaluate("""(()=>{const mk=(id,pt,x)=>Object.assign({id,t:'house',st:'a',title:'عقار '+id,gov:'كركوك',city:'عرفة',price:400000,size:200,phone:'07700000001',owner:'07700000001',ok:1,pd:0,rj:0,ts:Date.now(),pt,pp:'rent',wa:'o',el:'t'},x||{});
              S.props=[mk(1,'o'),mk(2,'f'),mk(3,'b',{pp:'sale',sd:'m',wa:'',el:''}),mk(4,'')];S.me={guest:1};tab='home';detail=null;F.pt='';draw()})()""");await W(700)
            t=await u.evaluate("document.querySelector('#list').textContent")
            await u.evaluate("F.pp='sale';draw()");await W(400)
            t+=await u.evaluate("document.querySelector('#list').textContent")
            await u.evaluate("F.pp='rent';draw()");await W(400)
            ck('شارات المالك/المكتب/الدلال على البطاقات', 'مالك' in t and 'مكتب عقاري' in t and 'دلال' in t, t[:200])
            await u.evaluate("fOpen()");await W(500);await u.evaluate("fSet('pt','o')");await W(300);await u.evaluate("closeSheet()");await W(300)
            ck('فلتر مالك فقط', await u.evaluate("document.querySelectorAll('#list .card').length==1&&document.querySelector('#list').textContent.includes('عقار 1')"))
            await u.evaluate("fSet('pt','')");await W(300)
            await u.evaluate("fOpen()");await W(400);await u.evaluate("fSet('t','sale')");await W(300)
            ck('فلتر البيع: خيار السند يظهر والماء يختفي', await u.evaluate("(()=>{const x=$('shl').innerText;return x.includes('نوع السند')&&!x.includes('الماء')})()"))
            await u.evaluate("fSet('t','rent')");await W(300)
            ck('فلتر الإيجار: الماء والكهرباء يظهرون', await u.evaluate("(()=>{const x=$('shl').innerText;return x.includes('الماء')&&x.includes('الكهرباء')&&!x.includes('نوع السند')})()"))
            await u.evaluate("fSet('t','');closeSheet()");await W(300)
            ck('رجوع للكل', await u.evaluate("document.querySelectorAll('#list .card').length==3"))
            await u.evaluate("detail=1;draw()");await W(400)
            dt=await u.evaluate("document.querySelector('.dig').textContent.replace(/\\s+/g,' ')")
            ck('تفاصيل الإيجار: ماء على المؤجر وكهرباء على المستأجر', 'فاتورة الماءعلى المؤجر' in dt and 'فاتورة الكهرباءعلى المستأجر' in dt, dt)
            await u.evaluate("detail=3;draw()");await W(400)
            ck('تفاصيل البيع: نوع السند الطابو الصرف', 'الطابو الصرف' in await u.evaluate("document.querySelector('.dig').textContent"))
            # ---- contracts (client)
            await u.evaluate("""(()=>{const f=window.fetch;window.fetch=(x,o)=>{if(String(x).includes('ejari-auth')&&o&&o.body&&JSON.parse(o.body).action==='verify-pw')return Promise.resolve(new Response(JSON.stringify(JSON.parse(o.body).pw==='1234'?{ok:true}:{error:'bad_old'}),{headers:{'Content-Type':'application/json'}}));return f(x,o)};
              window.__db=[{id:'11111111-aaaa',title:'عقد إيجار بيت عرفة',kind:'rent',pid:null,pdf_path:'t.pdf',pdf_hash:null,a_phone:'07711111111',b_phone:'07722222222',a_name:null,b_name:null,a_sig:null,b_sig:null,a_at:null,b_at:null,status:'pending',done_at:null,exp:null,created_at:new Date().toISOString()}];
              window.__rpc=[];
              sb={auth:{getSession:async()=>({data:{session:{access_token:'t'}}})},from:t=>({select:()=>({order:()=>Promise.resolve({data:JSON.parse(JSON.stringify(__db))})}),delete:()=>({eq:()=>Promise.resolve({})})}),
                  rpc:async(n,a)=>{if(['story_can','market_by','cars_by','market_list','cars_list','story_feed'].includes(n))return{data:null};__rpc.push([n,a]);if(n==='sign_contract'){const c=__db[0];c.a_sig=a.p_sig;c.a_name=a.p_name;c.a_at=new Date().toISOString();if(c.b_at){c.status='done';c.done_at=new Date().toISOString();c.exp=new Date(Date.now()+30*864e5).toISOString()}return{data:c}}return{data:null}},
                  storage:{from:()=>({createSignedUrl:async()=>({data:{signedUrl:location.origin+'/t.pdf'}}),upload:async()=>({error:null}),remove:async()=>({})})}};
              S.me={phone:'07711111111',role:'user',name:'المؤجر'};tab='home';detail=null;F.pt='';})()""")
            await u.evaluate("loadCT()");await W(700)
            ck('بانر عقد بانتظار التوقيع بالرئيسية', 'عقد بانتظار توقيعك' in await u.evaluate("document.body.innerText"))
            await u.evaluate("go('ct')");await W(500)
            pt=await u.evaluate("document.body.innerText")
            ck('صفحة عقودي تعرض العقد وحالته', 'عقد إيجار بيت عرفة' in pt and 'بانتظار توقيعك' in pt and 'أنت: المؤجر' in pt, pt[:200])
            await u.evaluate("ctSign('11111111-aaaa')");await W(500)
            await u.evaluate("$('ctn').value='المؤجر الكامل';$('cta').checked=true;$('ctp').value='1234'")
            await u.evaluate("window.__al='';")
            await u.evaluate("ctDoSign()");await W(300)
            ck('يرفض بدون قراءة العقد', 'اقرأه' in await u.evaluate("__al"))
            await u.evaluate("SIGD.read=1;window.__al='';ctDoSign()");await W(300)
            ck('يرفض بدون توقيع مرسوم', 'ارسم' in await u.evaluate("__al"))
            box=await u.evaluate("(()=>{const r=$('ctc').getBoundingClientRect();return [r.left,r.top,r.width,r.height]})()")
            await u.mouse.move(box[0]+30,box[1]+40);await u.mouse.down()
            for i in range(20): await u.mouse.move(box[0]+30+i*8,box[1]+40+(i%5)*10)
            await u.mouse.up()
            ck('رسم التوقيع يُسجَّل', await u.evaluate("SIGD.n>=8"), await u.evaluate("SIGD.n"))
            await u.evaluate("$('ctp').value='wrong';window.__al='';ctDoSign()");await W(600)
            ck('كلمة سر غلط ما توقّع', 'غلط' in await u.evaluate("__al") and await u.evaluate("__rpc.length")==0, await u.evaluate("__al"))
            await u.evaluate("$('ctp').value='1234';ctDoSign()");await W(1200)
            ck('التوقيع الصحيح يستدعي sign_contract', await u.evaluate("__rpc.length==1&&__rpc[0][0]==='sign_contract'&&__rpc[0][1].p_sig.startsWith('data:image/png;base64,')&&__rpc[0][1].p_name==='المؤجر الكامل'"))
            ck('الحالة: بانتظار الطرف الآخر', 'بانتظار الطرف الآخر' in await u.evaluate("document.body.innerText"))
            # other party signed -> done -> final pdf
            await u.evaluate("(()=>{const c=__db[0];c.b_sig=c.a_sig;c.b_name='المستأجر';c.b_at=new Date().toISOString();c.status='done';c.done_at=new Date().toISOString();c.exp=new Date(Date.now()+30*864e5).toISOString()})()")
            await u.evaluate("loadCT()");await W(700)
            pt=await u.evaluate("document.body.innerText")
            ck('مكتمل مع عدّاد 30 يوم وزر النسخة النهائية', 'مكتمل' in pt and '30 يوم' in pt and 'تنزيل النسخة النهائية' in pt, pt[:300])
            async with u.expect_download() as dl:
                await u.evaluate("ctFinal('11111111-aaaa')")
            d=await dl.value;path=await d.path()
            from pypdf import PdfReader
            rd=PdfReader(path)
            ck('النسخة النهائية = الأصل + صفحة التوقيع', len(rd.pages)==2, len(rd.pages))
            ck('اسم الملف عربي وينتهي بـ pdf', d.suggested_filename.endswith('.pdf'), d.suggested_filename)
            # admin create flow (admin app)
            a=await ctx.new_page();a.on('pageerror',lambda e:ERR.append(str(e)))
            await a.goto(B+'admin/');await a.wait_for_timeout(800)
            await a.evaluate("(()=>{localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')})()");await a.reload();await a.wait_for_timeout(900)
            await a.fill('#ph','07705020400');await a.fill('#pw','0770');await a.click('button:has-text("دخول")');await a.wait_for_timeout(2000)
            await a.evaluate("""(()=>{window.__al='';window.alert=m=>{window.__al=m};window.__up=[];window.__rpc=[];window.__db=[];
              sb.rpc=async(n,x)=>{__rpc.push([n,x]);return{data:'new-id'}};
              sb.storage.from=()=>({upload:async(p,b)=>{__up.push([p,b.size]);return{error:null}},remove:async()=>({}),createSignedUrl:async()=>({data:{signedUrl:'x'}})});
              const o=sb.from.bind(sb);sb.from=t=>t==='contracts'?{select:()=>({order:()=>Promise.resolve({data:__db})})}:o(t);
              tab='aset';AGO['العقود الإلكترونية']=1;draw()})()""");await a.wait_for_timeout(600)
            ck('قسم العقود بإعدادات الأدمن', await a.evaluate("!!document.getElementById('cat')&&!!document.getElementById('caf')"))
            await a.fill('#cat','عقد تجريبي');await a.fill('#caa','07711111111');await a.fill('#cab','07722222222')
            await a.evaluate("window.__al=''");await a.evaluate("ctCreate()");await a.wait_for_timeout(300)
            ck('يطلب ملف PDF', 'PDF' in await a.evaluate("__al"))
            await a.set_input_files('#caf',os.path.join(DIST,'t.pdf'))
            await a.evaluate("ctCreate()");await a.wait_for_timeout(1000)
            ck('رفع الملف + create_contract بالمعاملات الصحيحة', await a.evaluate("__up.length==1&&__up[0][0].endsWith('.pdf')&&__rpc.some(r=>r[0]==='create_contract'&&r[1].p_a==='07711111111'&&r[1].p_b==='07722222222'&&r[1].p_hash.length==64&&r[1].p_path===__up[0][0])"), await a.evaluate("JSON.stringify([__up,__rpc.map(r=>r[0]),__al])"))
            await a.fill('#cat','عقد ثاني');await a.fill('#caa','0771');await a.fill('#cab','07722222222');await a.evaluate("window.__al='';ctCreate()");await a.wait_for_timeout(300)
            ck('رقم غير صالح مرفوض', 'غير صالح' in await a.evaluate("__al"))
        except Exception:
            ck('سيناريو',False,traceback.format_exc()[-600:])
        ck('لا أخطاء JS',not ERR,str(ERR))
        await br.close()
    srv.terminate();os.remove(os.path.join(DIST,'t.pdf'));print(f"{sum(R)}/{len(R)}")
asyncio.run(main())
