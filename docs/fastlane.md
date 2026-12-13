# Fastlane — رفع بيانات ونسخ المتاجر

الملفات: `fastlane/` (Fastfile + Appfile + metadata + screenshots) و`Gemfile`. المصدر للنصوص هو `docs/play/listing.md` و`docs/appstore/listing.md`؛ عدّل هناك ثم انسخ للـ`fastlane/metadata` (أو أعد توليدها).

الأوامر ما تُشغَّل تلقائياً، وكلها تحتاج مفاتيح تضعها أنت بمتغيرات بيئة (لا تُحفظ بالمستودع):

## Google Play
1. أنشئ Service Account بـ Google Cloud وأعطه صلاحية على التطبيق من Play Console → Users and permissions، ونزّل ملف JSON.
2. `export PLAY_JSON_KEY_FILE=/path/key.json`
3. نصوص وصور المتجر: `bundle exec fastlane android metadata`
4. رفع الـAAB لمسار تجريبي: `bundle exec fastlane android release aab:/path/ejari-1.0.0.aab track:internal`
   (المسارات: internal / alpha = الاختبار المغلق / beta / production). يُرفع كمسودة.

## App Store
1. من App Store Connect → Users and Access → Integrations أنشئ API Key، ونزّل ملف `.p8`.
2. `export ASC_KEY_ID=… ASC_ISSUER_ID=… ASC_KEY_FILE=/path/AuthKey.p8`
3. `bundle exec fastlane ios metadata` (يرفع النصوص واللقطات فقط، بدون إرسال للمراجعة).
بناء الـIPA يبقى على Codemagic (`codemagic.yaml`).

## ملاحظات
- أطوال الحقول مفحوصة: عنوان Play ≤30، الوصف القصير ≤80، اسم iOS ≤30، العنوان الفرعي ≤30، النص الترويجي ≤170، الكلمات المفتاحية ≤100.
- لقطات الشاشة الحالية تجريبية؛ استبدلها بلقطات حقيقية قبل النشر العام.
- ما تم اختبار الأوامر لأن المفاتيح غير موجودة؛ أول تشغيل يكشف أي ملاحظة من المتجر.
