# WhatsApp OTP setup (Meta Cloud API)

1. developers.facebook.com -> Create app (type Business) -> add product WhatsApp.
2. Add a dedicated phone number (not registered in the normal WhatsApp app).
3. WhatsApp Manager -> Message templates -> Create:
   - Category: Authentication
   - Name: ejari_otp
   - Language: Arabic (ar)
   - Add copy-code button, keep "add security recommendation" on, code expiry 10 minutes.
4. Business Settings -> System users -> create one (Admin) -> assign the WhatsApp account -> Generate token (never expires) with whatsapp_business_messaging + whatsapp_business_management.
5. WhatsApp -> API Setup -> copy Phone number ID.
6. Supabase -> Edge Functions -> Secrets (enter yourself, never in chat):
   WA_TOKEN, WA_PHONE_ID, WA_TEMPLATE=ejari_otp, WA_LANG=ar
7. Tell Claude "تم": it deploys ejari-auth (index.ts + otp.ts) after your approval and tests via otp_log.

If WhatsApp fails or the template is not approved yet, the function falls back to OTPIQ automatically.
