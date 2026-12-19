"""Exercise AJERLI sign-in with an anonymous cache that cannot see the member."""
import asyncio
from pathlib import Path
import sys
from urllib.parse import urlsplit

from playwright.async_api import async_playwright
from _browser import CHROME

ROOT = Path(__file__).resolve().parents[1]
DIST = Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / "dist")
MOCK = (ROOT / "tools/mock_supabase.js").read_text() + "\n" + (ROOT / "tests/mock_ext.js").read_text()
BASE = "https://ejari.test/"


async def run():
    async with async_playwright() as pw:
        browser = await pw.chromium.launch(executable_path=CHROME, args=["--no-sandbox"])
        page = await browser.new_page(viewport={"width": 390, "height": 844}, service_workers="block")
        errors, guest_reads = [], []
        guest_gate = asyncio.Event()
        guest_gate.set()
        page.on("pageerror", lambda exc: errors.append(str(exc)))

        async def offline(route):
            url = route.request.url
            if not url.startswith(BASE):
                await route.abort()
            elif url.endswith("/vendor/supabase.js"):
                await route.fulfill(body=MOCK, content_type="application/javascript")
            elif url.startswith(BASE + "api/pub?"):
                guest_reads.append(url)
                await guest_gate.wait()
                await route.fulfill(json=[])
            else:
                path = DIST / (urlsplit(url).path.strip("/") or "index.html")
                if path.is_file():
                    await route.fulfill(path=path)
                else:
                    await route.abort()

        await page.route("**/*", offline)
        await page.add_init_script("""
          localStorage.ejari_ob='1';localStorage.ejari_tour2='1';localStorage.ejari_rvh='1';
          if(sessionStorage.coldBoot){
            localStorage.removeItem("ejari5_cache_user");sessionStorage.removeItem("coldBoot")
          }
        """)
        await page.goto(BASE)
        ready = "typeof HXL!=='undefined' && HXL===1"
        await page.wait_for_function(ready)
        assert await page.evaluate("G()") and any("t=profiles" in url for url in guest_reads)
        guest_reads.clear()
        await page.evaluate("""()=>{
          const db=JSON.parse(localStorage.MOCKDB),phone='07755550000',id='uid-'+phone;
          db.auth[phone]={id,pw:'fixture-only'};
          db.tables.profiles.push({id,phone,data:{phone,name:'عضو',role:'user',ban:0},
            updated_at:'2025-01-01T00:00:00Z'});
          localStorage.MOCKDB=JSON.stringify(db);
          // The visitor's earlier request is still in flight as the login completes.
          const original=fetchPub;
          fetchPub=(t,w)=>t==='profiles'?new Promise(r=>window.releaseGuest=r):original(t,w);
          window.pendingGuest=pull('profiles',true);
          fetchPub=original;
          goLogin()
        }""")
        await page.fill("#ph", "07755550000")
        await page.fill("#pw", "fixture-only")
        await page.evaluate("doLogin()")
        signed_in = "BOOT && ME_ID==='uid-07755550000' && S.me?.phone==='07755550000' && !G() && !$('ph')"
        assert await page.evaluate(signed_in), "Login succeeded but the app lost the authenticated profile"
        assert not guest_reads, "A signed-in read used the public cache"
        print("PASS private profile at login")
        await page.evaluate("()=>{releaseGuest([]);return pendingGuest}")
        assert await page.evaluate(signed_in + " && ID2PH[ME_ID]===S.me.phone")
        print("PASS late guest response ignored")
        await page.evaluate("sessionStorage.coldBoot='1'")
        await page.reload()
        await page.wait_for_function(ready)
        assert await page.evaluate(signed_in) and not guest_reads
        assert await page.evaluate("!!localStorage.getItem('ejari-auth-user')")
        print("PASS session restored with no profile cache")
        await page.evaluate("""()=>{
          const db=JSON.parse(localStorage.MOCKDB);
          localStorage.savedRows=JSON.stringify(db.tables.profiles);
          db.tables.profiles=[];localStorage.MOCKDB=JSON.stringify(db);
          sessionStorage.coldBoot='1'
        }""")
        await page.reload()
        await page.wait_for_function(ready)
        state = await page.evaluate("""()=>({retry:!!$('retryProfile'), profile:!!S.me,
          session:!!localStorage.getItem('ejari-auth-user'), loaded:S.users.length,
          cached:!!localStorage.getItem(K+'_cache_'+APP)})""")
        assert state['retry'] and not state['profile'] and state['session'], (state, errors)
        print("PASS temporarily absent profile keeps session and offers retry")
        await page.evaluate("""()=>{
          const db=JSON.parse(localStorage.MOCKDB);
          db.tables.profiles=JSON.parse(localStorage.savedRows);localStorage.MOCKDB=JSON.stringify(db)
        }""")
        async with page.expect_navigation():
            await page.click("#retryProfile")
        await page.wait_for_function(ready)
        assert await page.evaluate(signed_in) and not guest_reads
        print("PASS retry recovers without credentials")
        await page.evaluate("""()=>{
          const cache=JSON.parse(localStorage.getItem(K+'_cache_'+APP));
          cache.uid='some-other-id';cache.S.users[0].name='wrong-account';
          localStorage.setItem(K+'_cache_'+APP,JSON.stringify(cache));
          localStorage.removeItem('ejari-auth-user')
        }""")
        guest_gate.clear()
        await page.reload(wait_until="domcontentloaded")
        await page.wait_for_function("typeof BOOT!=='undefined' && BOOT===1")
        try:
            assert await page.evaluate("G() && !S.users.length && !ME_ID && !HXL")
        finally:
            guest_gate.set()
        await page.wait_for_function(ready)
        print("PASS guest cannot restore an old account")
        await page.evaluate("""async()=>{
          goLogin();
          const original=sb.auth.setSession;
          sb.auth.setSession=async()=>({data:{user:null},error:{message:'offline'}});
          await startSession({access_token:'mock',refresh_token:'mock'});
          sb.auth.setSession=original;
        }""")
        assert await page.evaluate("!ME_ID && !!$('ph') && document.querySelector('.tst')?.textContent===tr(ERR.network)")
        print("PASS session error leaves login available")
        await page.evaluate("""async()=>{
          const original=fetchAll;
          // Exercise the SDK response that includes the verified user.
          const setSession=sb.auth.setSession;
          sb.auth.setSession=async session=>{
            await setSession(session);
            return sb.auth.getUser()
          };
          fetchAll=async(t,w)=>{
            if(t==='notifs')throw new Error('unavailable');
            if(t==='profiles')await new Promise(resolve=>setTimeout(resolve,80));
            return original(t,w)
          };
          $('ph').value='07755550000';$('pw').value='fixture-only';
          await doLogin();
          fetchAll=original
        }""")
        assert await page.evaluate(signed_in)
        print("PASS a secondary error does not race profile loading")
        r = await page.evaluate("""async()=>{
          await pull('dlv_providers');S.dlp=S.dlp||[];
          S.dlp.push({id:S.me.phone,u:S.me.phone,n:'مياه الاختبار',ks:['water'],ar:['القلعة'],pr:[{k:'water',n:'جالون',p:1500,u:'جالون'}],fee:0,h24:1,on:0,ok:0,pd:1,rj:0,rr:'',rt:{n:0,s:0},jobs:0});
          save();await pull('dlv_providers');
          return S.dlp.some(x=>x.id===S.me.phone)}""")
        assert r, r
        print("PASS a refresh right after saving does not drop the unsent delivery signup")
        await page.evaluate("logout()")
        assert await page.evaluate("""!ME_ID && G() && !localStorage.getItem('ejari-auth-user')
            && !S.users.length && !Object.keys(ID2PH).length""")
        assert not errors, errors
        print("PASS explicit logout")
        r = await page.evaluate("""async()=>{
          const of=window.fetch,calls=[];let n=0,rf=0;const orf=sb.auth.refreshSession;
          window.fetch=async(u,o)=>{calls.push(new Headers(o.headers).get('Authorization'));return new Response('{}',{status:n++===0?401:200})};
          sb.auth.refreshSession=async()=>{rf++;return {data:{session:{access_token:'NEW'}}}};
          const a=await authFetch('https://x.supabase.co/rest/v1/props',{method:'POST',headers:{Authorization:'Bearer OLD'},body:'{}'});
          n=0;const b=await authFetch('https://x.supabase.co/rest/v1/props',{method:'GET',headers:{Authorization:'Bearer '+SB_KEY}});
          window.fetch=of;sb.auth.refreshSession=orf;
          return [a.status,rf,calls[0],calls[1],b.status,calls.length]}""")
        assert r == [200, 1, "Bearer OLD", "Bearer NEW", 401, 3], r
        print("PASS expired login token is refreshed once and the write retried")
        await browser.close()
        print("11/11")


asyncio.run(run())
