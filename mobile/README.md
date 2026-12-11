# إيجاري iOS (Capacitor)
يحتاج جهاز Mac + Xcode (أو Codemagic).
1. `bash ../scripts/build.sh`
2. `cd mobile && npm install && npx cap sync ios && npx cap open ios`
3. في Xcode: Signing & Capabilities ← Team الخاص بحسابك، Bundle ID `iq.ejari.app`
4. فعّل Push Notifications عند الحاجة، ثم Product ← Archive ← Distribute (TestFlight)
نسخة آبل تعمل بوضع المتجر (بدون محفظة/ترويج) كي لا تحتاج الدفع داخل التطبيق.
