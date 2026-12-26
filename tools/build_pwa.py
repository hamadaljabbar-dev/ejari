"""Builds an installable PWA folder (user app at the root, admin/ and cs/ sub-apps) from build/index.html."""
import sys, os, json, shutil
import os
from PIL import Image, ImageDraw

SRC, OUT, VER = sys.argv[1], sys.argv[2], sys.argv[3]
src = open(SRC, encoding='utf-8').read()
shutil.rmtree(OUT, ignore_errors=True)
os.makedirs(OUT + '/icons'); os.makedirs(OUT + '/admin'); os.makedirs(OUT + '/cs'); os.makedirs(OUT + '/tech')

NAVY, GOLD, GOLD2 = (11, 20, 42), (255, 210, 31), (255, 179, 0)
APPS = {
    'app':   dict(dir='',       APP='user',  T='أجرلي',          title='أجرلي | AJARLI',          full='أجرلي - عقارات · سيارات · خدمات · وظائف', desc='عقارات · سيارات · خدمات · وظائف: بيوت وشقق ومحلات ومخازن ومزارع وأراضٍ للإيجار والبيع.'),
    'admin': dict(dir='admin/', APP='admin', T='إدارة أجرلي',    title='أجرلي | الإدارة',        full='أجرلي - الإدارة',      desc='لوحة إدارة تطبيق أجرلي.'),
    'tech':  dict(dir='tech/',  APP='tech',  T='أجرلي للفنيين', title='أجرلي | الفنيون',      full='أجرلي - للفنيين',       desc='تطبيق الفنيين: استلم طلبات الصيانة (كهرباء، صبغ، إنترنت...) الأقرب لك.'),
    'cs':    dict(dir='cs/',    APP='cs',    T='دعم أجرلي',      title='أجرلي | خدمة العملاء',   full='أجرلي - خدمة العملاء', desc='تطبيق موظفي خدمة العملاء في أجرلي.'),
}

# ---------- icons (drawn at 4x then scaled down for smooth edges)
def glyph(dr, kind, cx, cy, u, col, w):
    L = lambda pts: dr.line(pts, fill=col, width=w, joint='curve')
    dot = lambda x, y: dr.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=col)
    if kind == 'app':      # open door in a leaning frame (brand mark)
        fr = [(cx - 8*u, cy + 10*u), (cx - 4*u, cy - 10*u), (cx + 8*u, cy - 10*u), (cx + 4*u, cy + 10*u), (cx - 8*u, cy + 10*u)]
        L(fr); [dot(*q) for q in fr]
        leaf = [(cx - 2*u, cy + 10*u), (cx + 0.5*u, cy - 6*u), (cx + 4*u, cy - 6*u), (cx + 1.5*u, cy + 10*u)]
        dr.polygon(leaf, fill=col)
    elif kind == 'admin':  # shield + tick
        pts = [(cx, cy - 10*u), (cx + 8*u, cy - 7*u), (cx + 8*u, cy - 1*u), (cx + 6*u, cy + 5*u), (cx, cy + 10*u), (cx - 6*u, cy + 5*u), (cx - 8*u, cy - 1*u), (cx - 8*u, cy - 7*u), (cx, cy - 10*u)]
        L(pts); [dot(*q) for q in pts]
        t = [(cx - 4*u, cy), (cx - 1*u, cy + 3*u), (cx + 4.5*u, cy - 3*u)]; L(t); [dot(*q) for q in t]
    elif kind == 'tech':   # wrench
        L([(cx - 8*u, cy + 8*u), (cx + 2*u, cy - 2*u)]); dot(cx - 8*u, cy + 8*u)
        dr.ellipse([cx + 0*u, cy - 10*u, cx + 10*u, cy + 0*u], fill=col)
        dr.polygon([(cx + 5*u, cy - 5*u), (cx + 11*u, cy - 9*u), (cx + 9*u, cy - 3*u)], fill=NAVY + (255,))
    else:                  # chat bubble with dots
        dr.rounded_rectangle([cx - 10*u, cy - 8*u, cx + 10*u, cy + 6*u], radius=5*u, fill=col)
        dr.polygon([(cx - 6*u, cy + 4*u), (cx - 8*u, cy + 10.5*u), (cx - 0.5*u, cy + 5*u)], fill=col)
        for k in (-5, 0, 5): r = 1.7*u; dr.ellipse([cx + k*u - r, cy - 1*u - r, cx + k*u + r, cy - 1*u + r], fill=NAVY + (255,))

def icon(kind, size, mode):
    S = size * 4
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    bg_gold = kind == 'app'
    # background
    bg = Image.new('RGBA', (S, S))
    gd = ImageDraw.Draw(bg)
    for y in range(S):
        t = y / S
        if bg_gold: c = (255, 255, 255) if size <= 48 else (245, 184, 0)
        else: c = tuple(int(NAVY[i] * (1 - t) + (29, 53, 107)[i] * t) for i in range(3))
        gd.line([(0, y), (S, y)], fill=c + (255,))
    mask = Image.new('L', (S, S), 0); md = ImageDraw.Draw(mask)
    if mode == 'any': md.rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * .22), fill=255)
    else: md.rectangle([0, 0, S, S], fill=255)
    im.paste(bg, (0, 0), mask)
    scale = .62 if mode != 'maskable' else .48           # maskable keeps the glyph inside the safe zone
    u = S * scale / 22
    col = NAVY + (255,) if bg_gold else GOLD + (255,)
    if kind == 'app':      # official brand lock-up (assets/brand/Ajarli.png: yellow frame + wordmark, transparent)
        lg = Image.open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'brand', 'Ajarli-logo-light.png' if size <= 48 else 'Ajarli-logo-reverse.png')).convert('RGBA')
        lg = lg.crop(lg.getbbox())
        w = int(S * (.58 if mode != 'maskable' else .42)); h = int(lg.height * w / lg.width)
        lg = lg.resize((w, h), Image.LANCZOS); im.alpha_composite(lg, ((S - w) // 2, (S - h) // 2))
    else: glyph(dr, kind, S / 2, S / 2, u, col, max(2, int(u * 2.1)))
    if not bg_gold and mode != 'maskable':
        md2 = ImageDraw.Draw(im); md2.rounded_rectangle([S*.03, S*.03, S*.97, S*.97], radius=int(S*.2), outline=GOLD + (90,), width=max(2, S // 90))
    im = im.resize((size, size), Image.LANCZOS)
    if mode == 'apple': im = im.convert('RGB')
    return im

for k in APPS:
    for sz, mode, name in [(32, 'any', f'{k}-32'), (192, 'any', f'{k}-192'), (512, 'any', f'{k}-512'), (512, 'maskable', f'{k}-maskable-512'), (180, 'apple', f'{k}-180')]:
        icon(k, sz, mode).save(f'{OUT}/icons/{name}.png')
    if k == 'app':  # monochrome notification badge: white wordmark on transparent (Android tints it)
        _lg = Image.open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'brand', 'Ajarli-logo-light.png')).convert('RGBA')
        _lg = _lg.crop(_lg.getbbox()); _a = _lg.split()[3]
        for _sz in (96, 512):
            _w = int(_sz * .86); _h = int(_lg.height * _w / _lg.width)
            _m = _a.resize((_w, _h), Image.LANCZOS); _b = Image.new('RGBA', (_sz, _sz), (255, 255, 255, 0))
            _b.paste(Image.new('RGBA', (_w, _h), (255, 255, 255, 255)), ((_sz - _w) // 2, (_sz - _h) // 2), _m)
            _b.save(f'{OUT}/icons/app-badge-{_sz}.png')

# ---------- brand art: social preview (1200x630) and the river illustration used on the first screen
_BR = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'brand')
Image.open(os.path.join(_BR, 'Ajarli-og.png')).convert('RGB').save(f'{OUT}/icons/og.png', optimize=True)
_rv = Image.open(os.path.join(_BR, 'social', 'Ajerli-River.png')).convert('RGBA').crop((70, 400, 1000, 1200))
_px = _rv.load()
for _y in range(_rv.height):
    for _x in range(_rv.width):
        _r, _g, _bb, _a = _px[_x, _y]; _d = abs(_r - 201) + abs(_g - 249) + abs(_bb - 12)
        if _d < 60: _px[_x, _y] = (_r, _g, _bb, 0)
        elif _d < 140: _px[_x, _y] = (_r, _g, _bb, int(255 * (_d - 60) / 80))
_rv = _rv.resize((620, round(620 * _rv.height / _rv.width)), Image.LANCZOS); _rv.save(f'{OUT}/icons/hero-river.webp', quality=82, method=6)

# ---------- iOS splash / startup images (prevents a blank flash on launch)
SPLASHES = [
    (1290,2796,430,932,3),(1179,2556,393,852,3),(1284,2778,428,926,3),
    (1170,2532,390,844,3),(1125,2436,375,812,3),(1242,2688,414,896,3),
    (828,1792,414,896,2),(750,1334,375,667,2),(1242,2208,414,736,3),(640,1136,320,568,2),
]
for k in APPS:
    base = Image.open(f'{OUT}/icons/{k}-512.png').convert('RGBA')
    for (w,h,dw,dh,r) in SPLASHES:
        cv = Image.new('RGB', (w,h)); d = ImageDraw.Draw(cv)
        d.rectangle([0,0,w,h], fill=(18,18,18))
        ls = int(min(w,h)*0.34); lg = base.resize((ls,ls), Image.LANCZOS)
        cv.paste(lg, ((w-ls)//2, (h-ls)//2 - int(h*0.03)), lg)
        cv.save(f'{OUT}/icons/splash-{k}-{w}x{h}.png')

# ---------- pages + manifests
for k, a in APPS.items():
    P = '../' if a['dir'] else ''
    h = src.replace("const APP='user'", f"const APP='{a['APP']}'", 1).replace('<title>أجرلي | AJARLI</title>', f"<title>{a['title']}</title>", 1)
    splash_block = ''.join(
        f'<link rel="apple-touch-startup-image" media="(device-width: {dw}px) and (device-height: {dh}px) and (-webkit-device-pixel-ratio: {r}) and (orientation: portrait)" href="{P}icons/splash-{k}-{w}x{h}.png">'
        for (w,h,dw,dh,r) in SPLASHES)
    h = h.replace('{SPLASH}', splash_block)
    h = h.replace('{P}', P).replace('{N}', k).replace('{T}', a['T'])
    assert '{P}' not in h and '{N}' not in h
    open(f"{OUT}/{a['dir']}index.html", 'w', encoding='utf-8').write(h)
    m = dict(id=f"/{a['dir']}", name=a['full'], short_name=a['T'], description=a['desc'], lang='ar', dir='rtl',
             start_url='./', scope='./', display='standalone', orientation='portrait',
             background_color='#121212', theme_color='#F5B800', categories=['lifestyle', 'business'] if k == 'app' else ['business', 'productivity'],
             icons=[{'src': f'{P}icons/{k}-192.png', 'sizes': '192x192', 'type': 'image/png', 'purpose': 'any'},
                    {'src': f'{P}icons/{k}-512.png', 'sizes': '512x512', 'type': 'image/png', 'purpose': 'any'},
                    {'src': f'{P}icons/{k}-maskable-512.png', 'sizes': '512x512', 'type': 'image/png', 'purpose': 'maskable'}]
                   + ([{'src': f'{P}icons/app-badge-512.png', 'sizes': '512x512', 'type': 'image/png', 'purpose': 'monochrome'}] if k == 'app' else []))
    if k == 'app':
        m['shortcuts'] = [{'name': 'أضف عقار', 'url': './?a=add', 'icons': [{'src': 'icons/app-192.png', 'sizes': '192x192'}]},
                          {'name': 'الخريطة', 'url': './?a=map', 'icons': [{'src': 'icons/app-192.png', 'sizes': '192x192'}]},
                          {'name': 'الرسائل', 'url': './?a=inbox', 'icons': [{'src': 'icons/app-192.png', 'sizes': '192x192'}]}]
        if os.path.exists('/tmp/shot-home.png'):
            for n in ('home', 'detail'): shutil.copy(f'/tmp/shot-{n}.png', f'{OUT}/icons/screen-{n}.png')
            m['screenshots'] = [{'src': f'icons/screen-{n}.png', 'sizes': '780x1688', 'type': 'image/png', 'form_factor': 'narrow', 'label': l} for n, l in (('home', 'الصفحة الرئيسية'), ('detail', 'صفحة العقار'))]
    json.dump(m, open(f"{OUT}/{a['dir']}manifest.json", 'w', encoding='utf-8'), ensure_ascii=False, indent=1)

# ---------- self-hosted supabase-js (no render-blocking third-party CDN script; CDN stays as fallback)
os.makedirs(OUT + '/vendor', exist_ok=True)
for asset in ('mediabunny-1.66.8.js', 'mediabunny-LICENSE.txt', 'mediabunny-SOURCE.txt'):
    shutil.copy(os.path.join(os.path.dirname(__file__), 'vendor', asset), OUT + '/vendor/')
shutil.copy(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'vendor', 'supabase-2.45.4.js'), OUT + '/vendor/supabase.js')
shutil.copy(os.path.join(os.path.dirname(os.path.abspath(SRC)), 'i18n.js'), OUT + '/i18n.js')  # translations, loaded only for non-Arabic

# ---------- business contact (static, so Meta/Google reviewers and crawlers can read it without JavaScript)
BIZ = dict(legal='Hamad Abduljabbar', name='أجرلي', name_en='AJARLI', addr='كركوك، شارع المحافظة، العراق', addr_en='Al-Muhafaza Street, Kirkuk, Iraq',
           tel='+9647723419060', tel_show='0772 341 9060', email='support@ejari.site')
CONTACT = ('<h2>معلومات التواصل</h2><p><b>' + BIZ['legal'] + '</b>، مالك ومشغّل منصة ' + BIZ['name'] + ' (' + BIZ['name_en'] + ')<br>العنوان: ' + BIZ['addr']
           + '<br>الهاتف: <a href="tel:' + BIZ['tel'] + '" dir="ltr">' + BIZ['tel_show'] + '</a><br>البريد الإلكتروني: <a href="mailto:'
           + BIZ['email'] + '">' + BIZ['email'] + '</a></p>')
_ld = json.dumps({'@context': 'https://schema.org', '@type': 'Organization', 'name': BIZ['name'], 'alternateName': BIZ['name_en'], 'founder': {'@type': 'Person', 'name': BIZ['legal']},
                  'url': 'https://ejari.site/', 'logo': 'https://ejari.site/icons/app-512.png', 'email': BIZ['email'], 'telephone': BIZ['tel'],
                  'address': {'@type': 'PostalAddress', 'streetAddress': 'Al-Muhafaza Street', 'addressLocality': 'Kirkuk', 'addressCountry': 'IQ'}},
                 ensure_ascii=False)
open(f'{OUT}/about.html', 'w', encoding='utf-8').write('''<!DOCTYPE html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>من نحن واتصل بنا | أجرلي</title><link rel="icon" href="icons/app-32.png">
<meta name="description" content="أجرلي (AJARLI): منصة عقارات وسيارات وخدمات ووظائف بكركوك، يملكها ويشغّلها Hamad Abduljabbar. العنوان: كركوك، شارع المحافظة. الهاتف: 0772 341 9060. البريد: support@ejari.site">
<script type="application/ld+json">''' + _ld + '''</script>
<style>body{margin:0;background:#F5F5F2;color:#111;font-family:Tahoma,system-ui,sans-serif;line-height:1.9}main{max-width:720px;margin:auto;padding:20px}h1{background:#F5B800;color:#111;display:inline-block;padding:2px 12px;border-radius:8px}h2{color:#111;font-size:18px;margin-top:26px;border-right:5px solid #F5B800;padding-right:10px}a{color:#111;font-weight:700}.m{color:#666;font-size:13px}.en{direction:ltr;text-align:left;background:#fff;border-radius:10px;padding:4px 14px;margin-top:28px}</style></head><body><main>
<h1>من نحن</h1>
<p><b>أجرلي (AJARLI)</b> منصة عقارات يملكها ويشغّلها <b>Hamad Abduljabbar</b> من كركوك لإيجار وبيع البيوت والشقق والمحلات والمخازن والأراضي، وبيها كذلك السيارات والوظائف وخدمات الصيانة والنقل. تشتغل كتطبيق على أندرويد وآيفون ومن المتصفح.</p>
''' + CONTACT + '''
<div class="en"><h2 style="border-right:0;border-left:5px solid #F5B800;padding-left:10px">About AJARLI</h2><p><b>AJARLI</b> is a real-estate platform owned and operated by <b>Hamad Abduljabbar</b>, Kirkuk, Iraq, for renting and selling homes, apartments, shops, warehouses and land, with cars, jobs and home services.<br><b>Address:</b> ''' + BIZ['addr_en'] + '''<br><b>Phone:</b> <a href="tel:''' + BIZ['tel'] + '''">+964 772 341 9060</a><br><b>Email:</b> <a href="mailto:''' + BIZ['email'] + '''">''' + BIZ['email'] + '''</a></p></div>
<p class="m"><a href="./">← رجوع لأجرلي</a> · <a href="privacy.html">سياسة الخصوصية</a> · <a href="terms.html">شروط الاستخدام</a> · <a href="delete-account.html">حذف الحساب</a></p></main></body></html>''')

# ---------- privacy page
open(f'{OUT}/privacy.html', 'w', encoding='utf-8').write('''<!DOCTYPE html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>سياسة الخصوصية | أجرلي</title><link rel="icon" href="icons/app-32.png">
<style>body{margin:0;background:#F5F5F2;color:#111;font-family:Tahoma,system-ui,sans-serif;line-height:1.9}main{max-width:720px;margin:auto;padding:20px}h1{background:#F5B800;color:#111;display:inline-block;padding:2px 12px;border-radius:8px}h2{color:#111;font-size:18px;margin-top:26px;border-right:5px solid #F5B800;padding-right:10px}a{color:#111;font-weight:700}.m{color:#666;font-size:13px}</style></head><body><main>
<h1>سياسة الخصوصية</h1><p class="m">آخر تحديث: ''' + __import__('datetime').date.today().isoformat() + '''</p>
<p>توضح هذه الصفحة شنو البيانات اللي يجمعها تطبيق أجرلي وشلون نستخدمها.</p>
<h2>البيانات اللي نجمعها</h2><ul><li>رقم الهاتف والاسم واسم المستخدم وصورة الحساب (اختيارية).</li><li>الإعلانات اللي تنشرها: الصور والفيديو والوصف والسعر وموقع العقار على الخريطة.</li><li>الرسائل ويا المعلنين وويا خدمة العملاء، والتقييمات والمفضلة والمتابعات.</li><li>موقعك الحالي، فقط إذا ضغطت "موقعي" ووافقت، ويُستخدم لحساب المسافة ولا يُحفظ.</li><li>عند تقديم طلب على عقار "عائلة خاصة": اسمك وعدد أفراد عائلتك وفئة راتبك ومكان عملك ورقم موبايلك. هذي البيانات تظهر فقط لصاحب ذلك العقار ولخدمة العملاء، وتگدر تسحب طلبك بأي وقت.</li><li>عند التقديم على وظيفة بقسم وظّفني: اسمك ورقمك والسيرة الذاتية اللي ترفعها. تظهر فقط لصاحب الوظيفة، وتنحذف ملفات السيرة تلقائياً بعد انتهاء الوظيفة بأسبوع.</li><li>عند تفعيل الإشعارات: معرّف إشعارات جهازك، حتى نوصل لك التنبيهات. وعند حظر مستخدم: نحفظ الحظر بشكل خاص بيك.</li><li>عند تفعيل تنبيه سيارة: مواصفات السيارة اللي تطلبها حتى نرسل لك إشعاراً إذا نزلت سيارة مطابقة.</li><li>عند طلب خدمة صيانة أو نقل: الخدمات المطلوبة وموقعك على الخريطة وعنوانك ورقم هاتفك. تظهر لخدمة العملاء، ويمكن مشاركتها مع الفني اللي ينفذ الطلب.</li></ul>
<h2>شلون نستخدمها</h2><ul><li>لعرض إعلانك للناس وتمكينهم من التواصل وياك.</li><li>لمراجعة الإعلانات من خدمة العملاء قبل نشرها.</li><li>للرد على استفساراتك وحل المشاكل.</li></ul><p>ما نبيع بياناتك لأي جهة.</p>
<h2>اللي يشوفه الناس</h2><p>عنوان الإعلان وصوره وسعره ورقم الهاتف اللي تكتبه بالإعلان واسمك بصفحتك الشخصية تكون ظاهرة لكل مستخدمي التطبيق.</p>
<h2>حذف حسابك</h2><p>تگدر تحذف حسابك وإعلاناتك ورسائلك من: حسابي ← الإعدادات ← حذف حسابي. أو بدون التطبيق من صفحة <a href="delete-account.html">حذف الحساب</a>.</p>
<h2>تواصل ويانا</h2><p>لأي سؤال عن خصوصيتك تواصل ويا خدمة العملاء من داخل التطبيق، أو راسلنا على <a href="mailto:support@ejari.site">support@ejari.site</a>.</p>
''' + CONTACT + '''
<p class="m"><a href="./">← رجوع لأجرلي</a> · <a href="about.html">من نحن</a></p></main></body></html>''')

# ---------- terms page
open(f'{OUT}/terms.html', 'w', encoding='utf-8').write('''<!DOCTYPE html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>شروط الاستخدام | أجرلي</title><link rel="icon" href="icons/app-32.png">
<style>body{margin:0;background:#F5F5F2;color:#111;font-family:Tahoma,system-ui,sans-serif;line-height:1.9}main{max-width:720px;margin:auto;padding:20px}h1{background:#F5B800;color:#111;display:inline-block;padding:2px 12px;border-radius:8px}h2{color:#111;font-size:18px;margin-top:26px;border-right:5px solid #F5B800;padding-right:10px}a{color:#111;font-weight:700}.m{color:#666;font-size:13px}</style></head><body><main>
<h1>شروط الاستخدام</h1><p class="m">آخر تحديث: ''' + __import__('datetime').date.today().isoformat() + '''</p>
<p>أجرلي منصة تربط المؤجرين والباحثين عن العقارات. باستخدامك التطبيق توافق على الشروط التالية.</p>
<h2>الإعلانات</h2><ul><li>تلتزم بأن معلومات إعلانك (النوع والسعر والموقع والصور) صحيحة وتخص عقاراً تملكه أو مخوّل بعرضه.</li><li>كل إعلان يراجعه فريقنا قبل النشر، وللفريق حق رفضه أو إخفاءه إذا خالف الشروط أو وصلت عنه بلاغات.</li><li>ممنوع الإعلانات الوهمية أو المكررة أو المضللة.</li></ul>
<h2>التعامل بين المستخدمين</h2><ul><li>أجرلي وسيط لعرض العقارات والتواصل، ولسنا طرفاً بعقد الإيجار أو البيع بين المؤجر والمستأجر.</li><li>نوصي بمعاينة العقار والتحقق من الأوراق قبل أي دفعة.</li><li>ممنوع الإساءة أو المضايقة أو مشاركة بيانات الآخرين بدون إذنهم.</li></ul>
<h2>العائلة الخاصة</h2><p>بيانات المتقدمين تُستخدم فقط لاختيار المستأجر، ولا يجوز استخدامها لغرض آخر أو مشاركتها مع جهات ثانية.</p>
<h2>خدمات الصيانة والنقل</h2><p>الطلبات تُحوَّل لفنيين أو شركاء تنفيذ، وتتفق على الأجور مباشرة قبل بدء العمل.</p>
<h2>الإيقاف</h2><p>نحتفظ بحق إيقاف الحسابات المخالفة. وتگدر تحذف حسابك بأي وقت من حسابي ← الإعدادات.</p>
<h2>تواصل ويانا</h2><p>لأي استفسار تواصل ويا خدمة العملاء من داخل التطبيق، أو راسلنا على <a href="mailto:support@ejari.site">support@ejari.site</a>.</p>
''' + CONTACT + '''
<p class="m"><a href="./">← رجوع لأجرلي</a> · <a href="privacy.html">سياسة الخصوصية</a> · <a href="about.html">من نحن</a></p></main></body></html>''')

# ---------- account deletion page (Google Play "Data deletion" URL: must work without installing the app)
open(f'{OUT}/delete-account.html', 'w', encoding='utf-8').write('''<!DOCTYPE html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>حذف الحساب | أجرلي</title><link rel="icon" href="icons/app-32.png">
<style>body{margin:0;background:#F5F5F2;color:#111;font-family:Tahoma,system-ui,sans-serif;line-height:1.9}main{max-width:720px;margin:auto;padding:20px}h1{background:#F5B800;color:#111;display:inline-block;padding:2px 12px;border-radius:8px}h2{color:#111;font-size:18px;margin-top:26px;border-right:5px solid #F5B800;padding-right:10px}a{color:#111;font-weight:700}.m{color:#666;font-size:13px}.en{direction:ltr;text-align:left;background:#fff;border-radius:10px;padding:4px 14px;margin-top:28px}</style></head><body><main>
<h1>حذف حسابك من أجرلي</h1>
<h2>من داخل التطبيق (فوري)</h2><ol><li>افتح تطبيق أجرلي وسجّل دخول.</li><li>روح إلى: حسابي ← الإعدادات ← <b>حذف حسابي</b>.</li><li>أكّد الحذف. ينحذف حسابك فوراً.</li></ol>
<h2>بدون التطبيق</h2><p>راسلنا على <a href="mailto:support@ejari.site?subject=%D8%B7%D9%84%D8%A8%20%D8%AD%D8%B0%D9%81%20%D8%AD%D8%B3%D8%A7%D8%A8">support@ejari.site</a> من نفس رقم الهاتف أو اذكره بالرسالة، بعنوان «طلب حذف حساب». نتحقق إن الحساب إلك وننفذ الطلب خلال 30 يوم كحد أقصى.</p>
<h2>شنو ينحذف</h2><ul><li>الحساب: الاسم ورقم الهاتف واسم المستخدم وصورة الحساب.</li><li>إعلاناتك وصورها وفيديوهاتها.</li><li>رسائلك، والمفضلة، والمتابعات، وطلبات "العائلة الخاصة" وطلبات الصيانة والنقل.</li></ul>
<h2>شنو ممكن يبقى</h2><p>سجلات الدفع (إن وجدت) نحتفظ بيها للمدة اللي يفرضها القانون فقط، وبعدها تنحذف. ما نحتفظ بأي بيانات ثانية بعد الحذف.</p>
<div class="en"><h2 style="border-right:0;border-left:5px solid #F5B800;padding-left:10px">Delete your AJARLI account</h2><p><b>In the app:</b> Account → Settings → Delete my account → confirm. Deletion is immediate.<br><b>Without the app:</b> email <a href="mailto:support@ejari.site">support@ejari.site</a> with the subject "Account deletion" and your phone number. We verify ownership and delete within 30 days.<br><b>Deleted:</b> profile (name, phone, username, photo), listings and media, messages, favourites, follows, applications and service requests.<br><b>Kept:</b> payment records only, for the period required by law.</p></div>
''' + CONTACT + '''
<p class="m"><a href="./">← رجوع لأجرلي</a> · <a href="privacy.html">سياسة الخصوصية</a> · <a href="terms.html">شروط الاستخدام</a> · <a href="about.html">من نحن</a></p></main></body></html>''')

# ---------- service worker
files = ['./', './index.html', './manifest.json', './vendor/supabase.js', './icons/app-192.png', './icons/app-180.png']  # essentials only: everything else is cached when first used (keeps updates fast on slow networks)
open(f'{OUT}/sw.js', 'w', encoding='utf-8').write('''/* AJARLI service worker: works offline, pages update on the next open */
const V='ejari-''' + VER + '''';
const CORE=''' + json.dumps(files) + ''';
const IMGC='ejari-img',IMGMAX=150;
/* listing photos: show the saved copy at once (works offline), refresh it in the background, keep only the newest IMGMAX */
function imgSwr(r,e){return caches.open(IMGC).then(async c=>{const m=await c.match(r.url);
 const net=fetch(r.url,{mode:'cors'}).then(res=>{if(!res.ok)return res;return c.put(r.url,res.clone()).then(()=>c.keys()).then(ks=>{if(ks.length>IMGMAX)return Promise.all(ks.slice(0,ks.length-IMGMAX).map(k=>c.delete(k)))}).then(()=>res,()=>res)}).catch(()=>m||Response.error());
 if(m){e.waitUntil(net.catch(()=>{}));return m}return net})}
self.addEventListener('install',e=>{e.waitUntil(caches.open(V).then(c=>Promise.all(CORE.map(u=>c.add(u).catch(()=>{})))))});\nself.addEventListener('message',e=>{if(e.data&&e.data.type==='SKIP_WAITING')self.skipWaiting();if(e.data&&e.data.type==='PREFS')e.waitUntil(caches.open('ejari-prefs').then(c=>c.put('p',new Response(JSON.stringify({s:e.data.s,v:e.data.v})))))});
self.addEventListener('push',e=>{let d={};try{d=e.data?e.data.json():{}}catch(_){d={body:e.data&&e.data.text()}}
 const scope=new URL('./',self.location.href).href,adm=/^(admin|cs)\\//.test(d.url||''),ic=scope+'icons/'+(adm?(d.url||'').split('/')[0]:/^svo|^svmt/.test(d.tag||'')?'tech':'app')+'-192.png';
 e.waitUntil((async()=>{const o={body:d.body||'',icon:ic,badge:scope+'icons/app-badge-96.png',tag:d.tag||undefined,renotify:!!d.tag,dir:'rtl',lang:'ar',data:{url:d.url||''}};
  if(/^svo/.test(d.tag||'')){let p={s:1,v:1};try{const r=await caches.open('ejari-prefs').then(c=>c.match('p'));if(r)p=await r.json()}catch(_){}o.requireInteraction=true;
   // The web platform has no independent sound control for vibration-only alerts.
   if(!p.s&&!p.v)o.silent=true;
   else{o.silent=false;o.vibrate=p.v?[180,80,180,100,420,300,250]:[]}}
  try{return await self.registration.showNotification(d.title||'أجرلي',o)}
  catch(err){if(err.name!=='TypeError')throw err;delete o.vibrate;delete o.requireInteraction;return self.registration.showNotification(d.title||'أجرلي',o)}})())});
self.addEventListener('notificationclick',e=>{e.notification.close();const scope=new URL('./',self.location.href).href,u=new URL((e.notification.data&&e.notification.data.url)||'',scope).href,base=u.split('?')[0];
 e.waitUntil(self.clients.matchAll({type:'window',includeUncontrolled:true}).then(cs=>{const c=cs.find(c=>c.url.split('?')[0]===base);if(c)return c.navigate(u).then(w=>(w||c).focus()).catch(()=>c.focus());return self.clients.openWindow(u)}))});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==V&&k!=='ejari-prefs'&&k!==IMGC).map(k=>caches.delete(k)))).then(()=>self.clients.claim()))});
self.addEventListener('fetch',e=>{const r=e.request;if(r.method!=='GET')return;const u=new URL(r.url);
 if(r.destination==='image'&&u.protocol==='https:'&&((/\\.supabase\\.co$/.test(u.hostname)&&u.pathname.startsWith('/storage/v1/object/public/'))||u.hostname==='media.ejari.site')){e.respondWith(imgSwr(r,e));return}
 const fonts=/fonts\\.(googleapis|gstatic)\\.com$/.test(u.hostname)||u.hostname==='cdn.jsdelivr.net';if(u.origin!==location.origin&&!fonts)return;
 if(r.mode==='navigate'){e.respondWith(fetch(r).then(res=>{const c=res.clone();caches.open(V).then(x=>x.put(r,c));return res}).catch(()=>caches.match(r,{ignoreSearch:true}).then(m=>m||caches.match(self.registration.scope+'index.html'))));return}
 e.respondWith(caches.match(r).then(m=>{const net=fetch(r).then(res=>{if(res.ok||res.type==='opaque'){const c=res.clone();caches.open(V).then(x=>x.put(r,c))}return res}).catch(()=>m);return m||net}))});
''')

open(f'{OUT}/README.txt', 'w', encoding='utf-8').write('''أجرلي - نسخة التثبيت على الموبايل (PWA) v''' + VER + '''

المجلد:
  index.html        تطبيق المستخدمين (الرابط الرئيسي)
  admin/            تطبيق الإدارة   ← الرابط/admin/
  cs/               تطبيق خدمة العملاء ← الرابط/cs/
  sw.js             يخلي التطبيق يشتغل بدون نت ويحدّث نفسه
  icons/            الأيقونات
  privacy.html      سياسة الخصوصية
  delete-account.html  صفحة حذف الحساب (رابط Google Play)

الرفع: ارفع المجلد كامل (مو ملف واحد) على استضافة HTTPS، مثل Netlify أو GitHub Pages أو Cloudflare Pages.
التثبيت: افتح الرابط من Chrome بالأندرويد ← يطلع زر "تثبيت"، أو من Safari بالآيفون ← مشاركة ← إضافة إلى الشاشة الرئيسية.
''')
print('built', OUT)
