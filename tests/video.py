import os
"""In-app video compression: accept big videos, shrink before upload."""
import asyncio, subprocess, sys, time, base64, json, traceback
from _browser import CHROME
from playwright.async_api import async_playwright
DIST = sys.argv[1]; PORT = sys.argv[2]; B = f'http://127.0.0.1:{PORT}/'
MOCK = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','tools','mock_supabase.js'), encoding='utf-8').read() + '\n' + open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'mock_ext.js'), encoding='utf-8').read()
R = []
def _fixture(path, size):
    if not os.path.exists(path):
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-f', 'lavfi', '-i', f'testsrc2=duration=8:size={size}:rate=30', '-f', 'lavfi', '-i', 'sine=frequency=440:duration=8', '-c:v', 'libx264', '-b:v', '9M', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', path], check=True)
_fixture('/tmp/big1080.mp4', '1920x1080'); _fixture('/tmp/big_portrait.mp4', '1080x1920')
def ck(n, ok, d=''):
    R.append(bool(ok)); print(('PASS ' if ok else 'FAIL ') + n + (f' -- {d}' if d and not ok else ''), flush=True)
def probe(path):
    o = subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'stream=codec_type,codec_name,width,height:format=duration,size', '-of', 'json', path], capture_output=True, text=True).stdout
    return json.loads(o)
def mean_vol(path):
    o = subprocess.run(['ffmpeg', '-i', path, '-af', 'volumedetect', '-vn', '-f', 'null', '-'], capture_output=True, text=True).stderr
    for l in o.splitlines():
        if 'mean_volume' in l: return float(l.split('mean_volume:')[1].split('dB')[0])
    return None
async def pick(u, path):
    """choose a video; the editor opens first, confirm it unchanged (as a user tapping Done)"""
    await u.set_input_files('input[onchange="setVid(this)"]', path)
    try:
        await u.wait_for_selector('#vde', timeout=6000)
        await u.wait_for_function("VE&&VE.d>0", timeout=8000)
        await u.evaluate("vdDone(1)")
    except Exception:
        pass

async def main():
    srv = subprocess.Popen(['python3', '-m', 'http.server', PORT, '--bind', '127.0.0.1'], cwd=DIST, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL); time.sleep(1)
    async with async_playwright() as p:
        br = await p.chromium.launch(executable_path=CHROME, args=['--no-sandbox', '--disable-gpu', '--autoplay-policy=no-user-gesture-required'])
        ctx = await br.new_context(viewport={'width': 390, 'height': 844}, service_workers='block')
        async def rsb(r):
            if 'supabase' in r.request.url: await r.fulfill(status=200, content_type='application/javascript', body=MOCK)
            else: await r.abort()
        await ctx.route('**/vendor/supabase.js', rsb); await ctx.route('**/cdn.jsdelivr.net/**', rsb); await ctx.route('**/fonts.g*/**', lambda r: r.abort()); await ctx.route('**/unpkg.com/**', lambda r: r.abort())
        ctx.set_default_timeout(15000)
        u = await ctx.new_page(); errs = []; u.on('pageerror', lambda e: errs.append(str(e)))
        dl = []; u.on('dialog', lambda d: (dl.append(d.message), asyncio.ensure_future(d.accept())))
        u.on("console", lambda msg: print(msg.text[:150], flush=True) if msg.text.startswith("Video conversion unavailable") else None)
        await u.goto(B); await u.wait_for_timeout(900)
        await u.evaluate("localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1')"); await u.reload(); await u.wait_for_timeout(1000)
        await u.evaluate("goLogin();LGM='up';SU={};draw()"); await u.wait_for_timeout(300)
        await u.fill('#su_n', 'علي'); await u.fill('#ph', '07711111111'); await u.click('button:has-text("إرسال رمز التحقق")'); await u.wait_for_timeout(700)
        code = await u.evaluate("JSON.parse(localStorage.MOCKDB).otp['07711111111'].code")
        await u.fill('#otp', code); await u.fill('#pw', '123456'); await u.click('button:has-text("إنشاء الحساب")'); await u.wait_for_timeout(1800)
        await u.evaluate("go('add')"); await u.wait_for_timeout(600)
        ck('MediaRecorder يدعم mp4 أو webm بهذا المتصفح', await u.evaluate("!!vidMime()"), await u.evaluate("vidMime()"))
        for name, path, ow, oh in [('أفقي 1080p', '/tmp/big1080.mp4', 1920, 1080), ('عمودي 1080x1920', '/tmp/big_portrait.mp4', 1080, 1920)]:
            try:
                orig = probe(path); osz = int(orig['format']['size'])
                t0 = time.time()
                await pick(u, path)
                await u.wait_for_function("DR.vp==null&&DR.vf", timeout=90000)
                el = time.time() - t0
                info = await u.evaluate("({size:DR.vf.size,type:DR.vf.type,txt:$('vs').textContent})")
                ck(f'{name}: الفيديو انضغط (من {osz/1e6:.1f} إلى {info["size"]/1e6:.1f} ميجا)', info['size'] < osz * 0.6, info)
                ck(f'{name}: النوع mp4/webm مقبول بالمخزن', info['type'] in ('video/mp4', 'video/webm'), info)
                b64 = await u.evaluate("new Promise(r=>{const f=new FileReader();f.onload=()=>r(f.result.split(',')[1]);f.readAsDataURL(DR.vf)})")
                out = '/tmp/out_' + ('h' if ow > oh else 'p') + '.' + ('mp4' if info['type'] == 'video/mp4' else 'webm'); open(out, 'wb').write(base64.b64decode(b64))
                pr = probe(out); vs = [s for s in pr['streams'] if s['codec_type'] == 'video']; au = [s for s in pr['streams'] if s['codec_type'] == 'audio']
                w, h = (vs[0].get('width', 0), vs[0].get('height', 0)) if vs else (0, 0)
                ck(f'{name}: الأبعاد صارت ≤720 للضلع القصير وبنفس النسبة', vs and min(w, h) <= 722 and abs(w / h - ow / oh) < 0.03, (w, h))
                dur = float(pr['format'].get('duration') or 0)
                ck(f'{name}: المدة محفوظة (~{dur:.1f}ث)', abs(dur - float(orig['format']['duration'])) < 2.5, dur)
                vol = mean_vol(out) if au else None
                ck(f'{name}: الصوت موجود وغير صامت', au and vol is not None and vol > -60, (bool(au), vol))
                print(f'   وقت الضغط {el:.1f}ث', flush=True)
            except Exception:
                ck(f'{name}: سيناريو الضغط', False, traceback.format_exc()[-500:])
        # leaving the app mid-compression pauses it, coming back resumes it (no failure)
        try:
            await u.evaluate("window.__h=0;Object.defineProperty(document,'hidden',{get:()=>!!window.__h,configurable:true})")
            await pick(u, '/tmp/big1080.mp4')
            await u.wait_for_function("/\\d+%/.test($('vs').textContent)&&+$('vs').textContent.match(/(\\d+)%/)[1]>=20", timeout=30000)
            await u.evaluate("window.__h=1;document.dispatchEvent(new Event('visibilitychange'))")
            await u.wait_for_timeout(600); a1 = await u.evaluate("$('vs').textContent")
            await u.wait_for_timeout(24000); a2 = await u.evaluate("[$('vs').textContent,DR.vp!=null,!!DR.vf]")
            ck('أثناء الخروج من التطبيق يوقف الضغط ولا يفشل (حتى بعد 24 ثانية)', a2[1] and not a2[2] and a1 == a2[0], (a1, a2))
            await u.evaluate("window.__h=0;document.dispatchEvent(new Event('visibilitychange'))")
            await u.wait_for_function("DR.vp==null&&DR.vf", timeout=60000)
            sz = await u.evaluate("DR.vf.size")
            b64 = await u.evaluate("new Promise(r=>{const f=new FileReader();f.onload=()=>r(f.result.split(',')[1]);f.readAsDataURL(DR.vf)})")
            open('/tmp/out_resume.mp4', 'wb').write(base64.b64decode(b64)); pr = probe('/tmp/out_resume.mp4'); dur = float(pr['format'].get('duration') or 0)
            ck('بعد الرجوع يكمل الضغط وينتهي بفيديو سليم ومدته صحيحة', sz < 4e6 and abs(dur - float(probe('/tmp/big1080.mp4')['format']['duration'])) < 2.5, (sz, dur))
        except Exception:
            ck('سيناريو الخروج والرجوع', False, traceback.format_exc()[-500:])
        # small video is passed through untouched
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'lavfi', '-i', 'testsrc2=size=640x360:rate=24:duration=3', '-c:v', 'libx264', '-b:v', '500k', '-pix_fmt', 'yuv420p', '/tmp/small.mp4'])
        sm = int(probe('/tmp/small.mp4')['format']['size'])
        await pick(u, '/tmp/small.mp4'); await u.wait_for_function("DR.vp==null&&DR.vf", timeout=30000)
        ck('الفيديو الصغير يُرفع كما هو بدون ضغط', await u.evaluate("DR.vf.size") == sm)
        # a corrupt file must not hang the publish form
        open('/tmp/bad.mp4', 'wb').write(b'not a video' * 1000)
        await pick(u, '/tmp/bad.mp4'); await u.wait_for_timeout(4000)
        st = await u.evaluate("[DR.vp==null, !!DR.vf, $('vs').textContent]")
        ck('ملف فيديو تالف: ما يعلّق النموذج وينرفض أو يمر بدون كراش', st[0] and not errs, (st, errs[:2]))
        ck('ماكو أخطاء JavaScript', not errs, errs[:3])
        await br.close()
    srv.terminate(); print('TOTAL', len(R), 'PASS', sum(R))
asyncio.run(main())
