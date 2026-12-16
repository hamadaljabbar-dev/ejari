"""Exercise the actual page with offline fixtures and simulated GPS, never a live location."""
import asyncio
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import sys
from threading import Thread
from playwright.async_api import async_playwright
from _browser import CHROME

ROOT = Path(__file__).resolve().parents[1]
MOCK = (ROOT/'tools/mock_supabase.js').read_text() + '\n' + (ROOT/'tests/mock_ext.js').read_text()

async def run(base):
    async with async_playwright() as pw:
        browser = await pw.chromium.launch(executable_path=CHROME, args=['--no-sandbox'])
        page = await browser.new_page(viewport={'width': 360, 'height': 790}, service_workers='block')
        errors = []
        page.on('pageerror', lambda exc: errors.append(str(exc)))
        async def offline(route):
            url = route.request.url
            if url.endswith('/vendor/supabase.js'):
                await route.fulfill(body=MOCK,content_type='application/javascript')
            elif url.startswith(base):
                await route.continue_()
            else:
                await route.abort()
        await page.route('**/*',offline)
        await page.add_init_script("localStorage.ejari_ob='1';localStorage.ejari_tour2='1';localStorage.ejari_rvh='1'")
        await page.goto(base)
        await page.wait_for_function("typeof BOOT!=='undefined' && BOOT")
        await page.evaluate("""()=>{
            window.pull=async()=>0;window.pullSoon=()=>{};
            S.me={phone:'07799999999',name:'مستخدم',role:'user'};LG=false;
            const c=document.createElement('canvas');c.width=600;c.height=400;
            const x=c.getContext('2d');x.fillStyle='#395a77';x.fillRect(0,0,600,400);
            window.photo=c.toDataURL('image/jpeg');
            S.props=[{id:1,title:'بيت عائلي للإيجار',city:'عرفة',gov:'كركوك',price:650000,size:220,rm:3,ba:2,photo,pp:'rent',t:'house'}];
            return shareP(1)
        }""")
        assert await page.evaluate("""()=>{
            const c=$('poster');return c.width===1080&&c.height===1080&&!$('posterSave').disabled&&
              c.getContext('2d').getImageData(300,350,1,1).data[2]>100
        }""")
        async with page.expect_download() as d:
            await page.click('#posterSave')
        assert (await d.value).suggested_filename=='EJARI-1.jpg'
        await page.evaluate("""()=>{
          closeSheet(1);window.calls=[];ME_ID='11111111-1111-1111-1111-111111111111';
          sb.rpc=async(name,args)=>{calls.push({name,args});return {data:name==='jobs_list'?[]:{ok:1}}};
          window.stUp=async()=>{};window.stPub=path=>'https://media.ejari.site/'+path;
          tab='home';draw()
        }""")
        await page.click('#nav button.pl')
        assert await page.locator('#sht .apk').count()==5
        await page.locator('#sht .apk').filter(has_text='انشر فرصة عمل').click()
        assert await page.locator('#sht #jf_t').is_visible()
        await page.fill('#jf_t','محاسب')
        await page.fill('#jf_d','مطلوب محاسب بخبرة سنتين')
        await page.click('#jobDesign [data-style=sea]')
        assert await page.locator('#jobPreview .sea').count()==1
        await page.set_input_files('#jobDesign input', str(Path(sys.argv[1])/'icons/app-192.png'))
        await page.wait_for_selector('#jobPreview img')
        assert await page.evaluate("jbLL('٣٥٫٤٧،٤٤٫٣١').join(',')==='35.47,44.31'")
        await page.evaluate("""()=>{
          window.clears=0;
          Object.defineProperty(navigator,'geolocation',{configurable:true,value:{
            watchPosition(ok,err){window.fix=(accuracy,latitude)=>ok({timestamp:Date.now(),coords:{latitude,longitude:44.31,accuracy}});window.deny=()=>err({code:1});return 4},
            clearWatch(){clears++}
          }});
          const t=jbGeo();fix(450,35);fix(18,35.47);return t
        }""")
        assert await page.input_value('#jf_ll')=='35.470000,44.310000'
        assert await page.evaluate("clears===1&&!$('jf_gb').disabled")
        await page.evaluate("()=>{const t=jbGeo();$('jf_ll').value='35.48,44.3';fix(8,36);return t}")
        assert await page.input_value('#jf_ll')=='35.48,44.3'
        await page.evaluate("()=>{const t=jbGeo();deny();return t}")
        assert 'اسمح' in await page.inner_text('#jf_ls')
        await page.evaluate("jbAdd()")
        assert await page.evaluate("""calls.some(c=>c.name==='jobs_add_card'&&c.args.p_theme==='sea'
             &&c.args.p_cover.endsWith('.jpg')&&c.args.p.la===35.48)""")
        await page.evaluate("""()=>{
          closeSheet(1);JB.l=[{id:'j1',t:'محاسب',co:'شركة النور',d:'الوصف',theme:'plum',ty:'f',u:'other'}];
          JB.ok=1;JB.t=Date.now();tab='jobs';draw()
        }""")
        await page.click('.jobPost .plum')
        assert 'قدّم الآن' in await page.inner_text('#sht')
        assert await page.evaluate("document.documentElement.scrollWidth<=innerWidth")
        assert not errors,errors
        await browser.close()
        print('14/14')

with ThreadingHTTPServer(('127.0.0.1',0),partial(SimpleHTTPRequestHandler,directory=sys.argv[1])) as server:
    Thread(target=server.serve_forever,daemon=True).start()
    asyncio.run(run('http://127.0.0.1:%s/'%server.server_port))
