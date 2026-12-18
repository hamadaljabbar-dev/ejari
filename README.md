# اجرلي / AJERLI

منصة عقارات عراقية (PWA) بثلاث واجهات: المستخدم (الجذر) و`admin/` و`cs/`.
الخلفية: Supabase (مشروع `ekwbasxspwqynfelyhkr`)، والاستضافة: Cloudflare Pages (`ejari-iq`).

## الهيكل
- `src/index.html` الكود الرئيسي (ملف واحد)
- `tools/` أدوات البناء (`build_pwa.py`) والتشفير (`pack.py`) ومحاكي Supabase للاختبار
- `tests/` اختبارات Playwright. تشغيل الكل: `scripts/test.sh` (يبني ثم يشغّل كل المجموعات)، أو واحدة: `python3 tests/e2e.py dist 8000`. تشتغل تلقائياً بكل دفع عبر `.github/workflows/ci.yml`. `tests/structure.py` يفحص كل الشاشات الرئيسية على 3 مقاسات موبايل (ما فيه فيض أفقي ولا أخطاء).
- `server/` دوال Supabase Edge (`ejari-auth`, `pay`, `push`, `ai`) ومخطط قاعدة البيانات
- `deploy/` ملفات الاستضافة (`_redirects`, `assetlinks.json`)
- `tools/vendor/` نسخة محلية من `supabase-js` (تتحمّل من نفس الموقع بدل CDN، والـCDN احتياط)
- `server/SECURITY_NOTES.md` ملاحظات فاحص Supabase (اللي مقصود واللي يحتاج تفعيل يدوي)

## البناء
```
scripts/build.sh 3.9.21      # يطلع dist/ للاختبار و deploy_out/ للنشر
```

## أسرار (لا تدخل git أبداً)
تُحفظ في لوحة Supabase فقط: `ANTHROPIC_API_KEY` ومفاتيح الدفع ومفاتيح VAPID الخاصة.
