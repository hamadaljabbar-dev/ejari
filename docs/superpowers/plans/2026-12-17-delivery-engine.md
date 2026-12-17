# محرك التوصيل (ماء RO وغاز) — خطة التنفيذ

> **للمنفّذ:** REQUIRED SUB-SKILL: استخدم superpowers:subagent-driven-development أو superpowers:executing-plans لتنفيذ الخطة مهمة بمهمة. الخطوات بصيغة `- [ ]`.

**الهدف:** زبون كركوك يطلب ماء RO أو غاز من مزود معتمد يغطي منطقته ويدفع عند الاستلام، والمزود يستلم الطلب ويقبله ويسلّمه، والإدارة توافق على المزودين.

**المعمارية:** جدولان جديدان بنمط `(id text, data jsonb)` مع RLS ومحرّكات حماية (guards). كل تغيير حساس (إنشاء الطلب، تغيير حالته، التقييم) يمرّ عبر دوال RPC تحسب الأسعار والتحقق بالسيرفر. الواجهة داخل `src/index.html` خلف مفتاح `cfg.dlv`.

**التقنية:** Postgres (Supabase) و`src/index.html` (ملف واحد، RTL) واختبارات Playwright بايثون و`@electric-sql/pglite` للـSQL (اختياري محلياً مثل `tests/cv_queue.mjs`).

**المواصفة:** `docs/superpowers/specs/2026-12-17-delivery-engine-design.md`

## قيود عامة (من المواصفة)
- واجهة عربية RTL بلهجة عراقية. اسم القسم **"توصيل"**، والماء **"ماء صافي (RO)"** (لأن "ماء" موجودة أصلاً بخدمات الفنيين).
- الدفع **عند الاستلام فقط**. لا عمولة. لا دفع إلكتروني. لا مزايدة. لا تتبع حي.
- التغطية **بأسماء المناطق** من `AREAS` الموجودة بالتطبيق (مو نصف قطر).
- الموافقة يدوية بدون رفع هوية.
- القسم **مخفي** لحد ما `S.cfg.dlv` يكون صح (الإدارة تشوفه دائماً).
- **أي تغيير على قاعدة الإنتاج يحتاج موافقة صريحة من صاحب المشروع.** المهام 1 إلى 3 تُكتب وتُختبر على pglite فقط.
- ملف واحد `src/index.html`، حد الـCSS بـ`tests/css_budget.txt` (233 حالياً)، ونسخة التطبيق `VER` بـ`src/index.html`.
- ما يتكسّر أي شي موجود: الاختبارات الـ35 تبقى خضراء.

## نقاط المراجعة (مدخلات ما تغطيها المهام صراحة، وكل واحدة لها اختبار بمهمتها)
1. زبون يعدّل السعر أو الكمية بالطلب: السيرفر يحسب الإجمالي من أسعار المزود ويرفض كمية خارج 1 إلى 20. (مهمة 2)
2. طلب لمزود غير معتمد، أو مغلق، أو ما يغطي المنطقة، أو **مزود يطلب من نفسه**: مرفوض. (مهمة 2)
3. مزود يغيّر حالة طلب مو له، أو يقفز حالة (مثلاً `new` إلى `done`): مرفوض. (مهمة 3)
4. ضغطة مزدوجة على "أرسل الطلب": طلب واحد فقط (مفتاح `cid` فريد). (مهمة 2 و5)
5. زائر بدون دخول: يتصفح المزودين، وعند الطلب تظهر شاشة الدخول بدل خطأ. (مهمة 5)
6. مزود بدون منتجات أو بدون مناطق: ما يقدر يُعتمد ولا يظهر. (مهمة 1)

---

## المهمة 1: جدول المزودين

**الملفات:**
- إنشاء: `server/migrations/20270103_dlv_providers.sql`
- اختبار: `tests/dlv_sql.mjs`

**الواجهات (Produces):**
- جدول `public.dlv_providers(id text primary key, data jsonb not null, updated_at timestamptz default now())`، و`id` = رقم هاتف المزود.
- شكل `data`: `u` (رقم المالك)، `n` (اسم المحل ≤60)، `ks` (مصفوفة من `'water'` و`'gas'`)، `ar` (مصفوفة أسماء مناطق ≤40، كل اسم ≤40 حرف)، `la`/`lo`، `h24` (0/1)، `hf`/`ht` (نص `HH:MM`)، `wa` (رقم واتساب `07xxxxxxxxx`)، `pr` (منتجات ≤20: `{k:'water'|'gas', n:text≤40, p:int 0..1000000, u:text≤20}`)، `fee` (int 0..50000)، `on` (0/1).
- حقول يملكها السيرفر فقط: `ok` و`pd` و`rj` و`rr` و`rt{n,s}` و`jobs` و`ts`.
- `public.dlv_clean(d jsonb) returns jsonb` تنظّف وتقيّد المدخلات.
- `public.dlv_prov_guard()` محرّك BEFORE INSERT OR UPDATE.
- سياسة القراءة: للـ`anon` و`authenticated` عندما `ok = 1`، أو المالك، أو `is_staff()`.

- [ ] **الخطوة 1: اكتب اختبار `tests/dlv_sql.mjs` (يفشل)** بنفس نمط `tests/cv_queue.mjs` (pglite بسكربت مؤقت، ينشئ الأدوار، ودالتين وهميتين `my_phone()` تقرأ `current_setting('test.phone')` و`is_staff()`). الاختبارات:
  - `insert by owner → ok=0, pd=1, on=0` (حتى لو أرسل `ok:1`).
  - `insert with id ≠ my_phone → rejected`.
  - `owner cannot set ok/rt/jobs on update`.
  - `staff can approve (ok=1, pd=0)`، وبعدها `on=1` يُقبل، وقبلها يُصفَّر.
  - `approve with empty pr or empty ar → rejected` (نقطة مراجعة 6).
  - `editing n, ks, ar or pr sends an approved provider back to review (ok=0, pd=1)`.
  - `anon select sees only ok=1 rows`.
  - تنظيف: منتج `p=-5` أو `p=9e9` يُرفض/يُقيَّد، منطقة بطول 200 تُقصّ، نوع `'x'` يُحذف.
- [ ] **الخطوة 2: شغّله وتأكد إنه يفشل.** `node tests/dlv_sql.mjs` ← يفشل لأن الملف غير موجود.
- [ ] **الخطوة 3: اكتب `server/migrations/20270103_dlv_providers.sql`** بالجدول والدالتين والسياسات (RLS مفعّل، حذف للـstaff فقط). اتبع بنية `server/migrations/20261204_techs.sql` (`techs_clean` و`techs_guard`)، وطابق الفروقات من الإنتاج: اقرأ تعريفهما الحقيقي بـ`pg_get_functiondef` قبل الكتابة، لأن ملفات الفنيين مكتوب عليها DRAFT.
- [ ] **الخطوة 4: شغّل الاختبار** `node tests/dlv_sql.mjs` ← ينجح كله.
- [ ] **الخطوة 5: Commit** `git add server/migrations/20270103_dlv_providers.sql tests/dlv_sql.mjs && git commit -m "dlv: providers table, guard and tests"`

## المهمة 2: جدول الطلبات ودالة إنشاء الطلب

**الملفات:**
- إنشاء: `server/migrations/20270103_dlv_orders.sql`
- تعديل: `tests/dlv_sql.mjs`

**الواجهات:**
- Consumes: `dlv_providers` من المهمة 1.
- Produces: جدول `public.dlv_orders(id text primary key, data jsonb not null, updated_at timestamptz default now())` بدون سياسات كتابة (كل الكتابة عبر RPC `security definer`)، وسياسة قراءة: الزبون `u` أو المزود `pv` أو `is_staff()`.
- شكل `data`: `u` و`pv` و`k` (`water`/`gas`) و`it` (مصفوفة `{n,p,q}` بأسماء وأسعار مأخوذة من المزود) و`sub` و`fee` و`tot` و`ar` و`note` (≤200) و`la`/`lo` و`st` (`new`/`acc`/`way`/`done`/`rej`/`cx`) و`ts` و`cid` و`rt`.
- `public.dlv_order(p_prov text, p_items jsonb, p_area text, p_note text, p_la numeric, p_lo numeric, p_cid text) returns text` — يرجع رقم الطلب. `p_items` = `[{"i": <فهرس المنتج بمصفوفة pr>, "q": <1..20>}]`.
- توسيع `notifs_guard` ليسمح بنوعين من الإشعارات من الـRPC فقط (علم `ejari.rpc`): `'dlo'` (طلب جديد للمزود) و`'dls'` (تغيّر حالة للزبون). اقرأ التعريف الحالي من الإنتاج وعدّل عليه، لا تكتبه من الصفر.

- [ ] **الخطوة 1: أضف اختبارات (تفشل)** بـ`tests/dlv_sql.mjs`:
  - `order total is computed from provider prices` (حتى لو العميل أرسل أي سعر، لا يوجد حقل سعر بالمدخلات أصلاً) ← `tot = sum(p*q) + fee`.
  - `q=0, q=21, empty items, index out of range, product of other kind → rejected` (نقطة 1).
  - `unapproved / on=0 / area not covered / ordering from yourself → rejected` (نقطة 2).
  - `same p_cid twice → returns the same order id, one row only` (نقطة 4).
  - `notification 'dlo' created for provider`.
  - `customer cannot insert/update dlv_orders directly`.
  - `anon cannot call dlv_order`.
- [ ] **الخطوة 2: شغّله وتأكد إنه يفشل.**
- [ ] **الخطوة 3: نفّذ `dlv_order` وجدول الطلبات والسياسات وتعديل `notifs_guard`.** يقفل صف المزود `for share`، ويستخدم `unique index on ((data->>'u'), (data->>'cid'))` لمنع التكرار.
- [ ] **الخطوة 4: شغّل الاختبار** ← ينجح.
- [ ] **الخطوة 5: Commit** `dlv: orders table and dlv_order rpc`

## المهمة 3: تغيير الحالة والإلغاء والتقييم

**الملفات:**
- تعديل: `server/migrations/20270103_dlv_orders.sql`، `tests/dlv_sql.mjs`

**الواجهات:**
- `public.dlv_status(p_order text, p_status text) returns void` — للمزود فقط. الانتقالات المسموحة: `new→acc`، `new→rej`، `acc→way`، `way→done`، و`acc→rej`.
- `public.dlv_cancel(p_order text) returns void` — للزبون فقط، من `new` أو `acc`.
- `public.dlv_rate(p_order text, p_stars int, p_note text default '') returns void` — للزبون، بعد `done`، مرة وحدة، من 1 إلى 5. يحدّث `rt` و`jobs` للمزود.
- كل تغيير حالة يرسل إشعار `'dls'` للطرف الثاني.

- [ ] **الخطوة 1: أضف اختبارات (تفشل):** `provider A cannot change provider B's order` و`new→done rejected` و`done→acc rejected` (نقطة 3) و`customer cancels new/acc but not way/done` و`rate once only, stars 0 or 6 rejected, rating before done rejected` و`provider rt/jobs updated after rating` و`'dls' notification reaches the other side`.
- [ ] **الخطوة 2: شغّله وتأكد إنه يفشل.**
- [ ] **الخطوة 3: نفّذ الدوال الثلاث** (`security definer`, `set search_path = public`، التحقق من `my_phone()`، وقفل صف الطلب `for update`).
- [ ] **الخطوة 4: شغّله** ← ينجح كله.
- [ ] **الخطوة 5: Commit** `dlv: status, cancel and rating rpcs`

## المهمة 4: طبقة البيانات والدوال النقية بالواجهة

**الملفات:**
- تعديل: `src/index.html`
- إنشاء: `tests/features19.py`
- تعديل: `scripts/test.sh` (أضف `features19` لقائمة `SUITES`)

**الواجهات:**
- تسجيل `dlv_providers` و`dlv_orders` بـ`RO` و`AP` (حالة `S.dlp` و`S.dlo`) و`WR` (`dlv_providers:'iu'`، والطلبات بدون كتابة). **لا تضفهما لـ`PUB`/`PRIV`**: تُسحبان عند فتح القسم فقط بـ`pull('dlv_providers')` و`pull('dlv_orders')`.
- `dlvOn(): boolean` = `!!(S.cfg&&S.cfg.dlv)||admin()`.
- `dlvCover(p, area: string): boolean` — `p.ar.includes(area)`.
- `dlvOpen(p, now: Date = new Date()): boolean` — `h24`، أو بين `hf` و`ht` (يدعم عبور منتصف الليل)، و`p.on == 1`.
- `dlvRank(list, area): list` — فقط المعتمدين المغطّين، المفتوح أولاً ثم التقييم ثم أرخص منتج.
- `dlvTotal(p, cart: {i:number,q:number}[]): {sub:number, fee:number, tot:number}` — نفس حساب السيرفر.

- [ ] **الخطوة 1: اكتب `tests/features19.py`** بنفس هيكل المجموعات الموجودة (`from _fixture import SETUP`، `_browser.py`). اختبارات نقية عبر `page.evaluate`: `dlvOn` مع `cfg.dlv` صح/خطأ/أدمن، و`dlvCover`، و`dlvOpen` (24 ساعة، نطاق عادي `08:00 to 22:00`، نطاق يعبر منتصف الليل `20:00 to 02:00`، و`on=0`)، و`dlvRank` (مفتوح أولاً، غير معتمد مستبعد)، و`dlvTotal` يطابق `(2*1500)+500 = 3500`.
- [ ] **الخطوة 2: شغّله ويفشل:** `python3 tests/features19.py dist 8873` (بعد `scripts/build.sh`).
- [ ] **الخطوة 3: نفّذ الدوال والتسجيل.**
- [ ] **الخطوة 4: شغّل المجموعة** ← تنجح.
- [ ] **الخطوة 5: Commit** `dlv: client data layer and pure helpers`

## المهمة 5: شاشات الزبون

**الملفات:** تعديل `src/index.html`، `tests/features19.py`، `tests/_fixture.py` (أضف الشاشات الجديدة لقائمة `PAGES` حتى تغطيها اختبارات الوصولية والهيكل).

**الواجهات:**
- حالة: `DLK` (النوع)، `DLA` (المنطقة)، `DLP` (المزود المفتوح)، وسلة `DLC: {i,q}[]`.
- `dlvEntry(): string` — بطاقة "توصيل" بالرئيسية (تُرجع نصاً فارغاً إذا `!dlvOn()`). حطها تحت الهيرو بالدالة الرئيسية `home()` (ابحث عن مكان بطاقة "ثبّت إعلانك").
- شاشات (`tab`): `'dlv'` → `dlvHome()` (اختيار ماء صافي (RO) أو غاز + المنطقة)، `dlvList()` (المزودون عبر `dlvRank`)، `dlvProv()` (التفاصيل + السلة + الملاحظة + زر "أرسل الطلب")، `'dlm'` → `dlvMine()` (طلباتي مع الحالة وإلغاء وتقييم).
- إجراءات: `dlvSend(): Promise<void>` يستدعي `sb.rpc('dlv_order', {p_prov, p_items, p_area, p_note, p_la, p_lo, p_cid})` مع `p_cid` عشوائي يتولّد مرة وحدة لكل محاولة، ويعطّل الزر أثناء الإرسال. و`dlvCancel(id)` و`dlvRateSend(id, stars)`.
- زائر (`S.me.guest` أو بدون `S.me`): يتصفح، وعند "أرسل الطلب" يفتح شاشة الدخول (نقطة 5).
- رسائل: لا مزودين بمنطقتك ← "ما اكو مزودين بمنطقتك هسه" + زر "جرب منطقة ثانية". طلب بلا رد ← "جرب مزود ثاني" ببطاقة الطلب.

- [ ] **الخطوة 1: اختبارات بـ`features19.py`** (تفشل): بحالة `S.cfg.dlv=1` وبيانات مزودين تجريبية: بطاقة الدخول تظهر وتختفي مع المفتاح، وقائمة المزودين تتصفى بالمنطقة، والسلة تحسب `3500`، و`dlvSend` يستدعي `sb.rpc` مرة وحدة بالمعاملات المتوقعة حتى بضغطتين متتاليتين (مع `sb.rpc` وهمية تسجّل الاستدعاءات)، والزائر يشوف شاشة الدخول، و"لا مزودين" تظهر.
- [ ] **الخطوة 2: شغّلها ويفشل.**
- [ ] **الخطوة 3: نفّذ الشاشات والإجراءات** بنفس أسلوب `svcPage` والبطاقات الموجودة. اسحب البيانات عند فتح القسم، ومرة كل 20 ثانية وأنت على `'dlm'` (نفس فكرة `svPoll`).
- [ ] **الخطوة 4: شغّل `features19` و`a11y` و`structure`** ← تنجح.
- [ ] **الخطوة 5: Commit** `dlv: customer screens`

## المهمة 6: شاشات المزود

**الملفات:** تعديل `src/index.html`، `tests/features19.py`، `tests/_fixture.py`

**الواجهات:**
- `dlvReg()` — تسجيل/تعديل (الاسم، الأنواع، مناطق متعددة من `AREAS`، الموقع بزر "موقعي"، ساعات العمل أو 24 ساعة، واتساب، رسوم التوصيل، المنتجات مع قوالب جاهزة: ماء "جالون 20 لتر" و"قنينة"، وغاز "جيم تبديل" و"جيم جديد").
- `dlvPSave(): void` يكتب صف `dlv_providers` (يُدفع تلقائياً بنظام `push` الموجود). رسالة واضحة: "تم الإرسال، بانتظار موافقة الإدارة".
- `dlvInc()` — طلبات المزود الواردة (`pv = me`) مع أزرار قبول/رفض/بالطريق/تم، وزر "متاح/مغلق" (`on`).
- `dlvSet(orderId: string, st: 'acc'|'rej'|'way'|'done'): Promise<void>` عبر `sb.rpc('dlv_status', ...)`.
- نقطة دخول للمزود: بالإعدادات "سجّل كمزود توصيل" (أو "طلبات التوصيل" إذا مسجّل).

- [ ] **الخطوة 1: اختبارات (تفشل):** النموذج يرفض الحفظ بلا منتجات أو بلا مناطق (نقطة 6)، وقالب المنتج يعبّي الاسم والوحدة، وحفظ ناجح يكتب الصف بالشكل المتفق عليه ويعرض "بانتظار الموافقة"، وأزرار الحالة تستدعي `dlv_status` بالقيمة الصحيحة، ومزود غير معتمد ما يشوف زر "متاح".
- [ ] **الخطوة 2: شغّلها ويفشل.**
- [ ] **الخطوة 3: نفّذ الشاشات.**
- [ ] **الخطوة 4: شغّل `features19` و`a11y` و`structure`.**
- [ ] **الخطوة 5: Commit** `dlv: provider screens`

## المهمة 7: شاشة الإدارة والمفتاح

**الملفات:** تعديل `src/index.html`، `tests/features19.py`

**الواجهات:**
- `dlvAdm(): string` — قائمة المزودين (الأحدث والمعلّق أولاً) بنفس نمط `techsAdm`: اعتماد، أو رفض مع سبب، أو إيقاف. وزر **"تشغيل/إيقاف قسم التوصيل"** يغيّر `S.cfg.dlv` ويكتب `settings` (مسموح للأدمن).
- أضفها لقائمة شاشات الإدارة بجانب `techsAdm`.

- [ ] **الخطوة 1: اختبارات (تفشل):** أدمن يشوف القائمة والزر، ومستخدم عادي لا. والاعتماد يضبط `ok=1,pd=0,rj=0`، والرفض يضبط `rj=1` و`rr`. والمفتاح يقلب `cfg.dlv`.
- [ ] **الخطوة 2: شغّلها ويفشل.**
- [ ] **الخطوة 3: نفّذ.**
- [ ] **الخطوة 4: شغّل `features19`.**
- [ ] **الخطوة 5: Commit** `dlv: admin review and feature switch`

## المهمة 8: التكامل والإصدار (بوابات موافقة)

**الملفات:** تعديل `src/index.html` (`VER`)، `docs/launch-checklist.md`، اختبارات تذكر رقم النسخة.

- [ ] **الخطوة 1:** ارفع `VER` من `1.0.194` إلى `1.0.195`، وابحث `grep -rn "1.0.194" tests` وحدّث أي اختبار يذكره.
- [ ] **الخطوة 2:** أضف قسم "توصيل" لـ`docs/launch-checklist.md` (تسجيل مزود، اعتماد، طلب، قبول، تسليم، تقييم، والقسم مخفي إذا المفتاح مطفي).
- [ ] **الخطوة 3:** شغّل `scripts/build.sh` ثم `scripts/test.sh` كامل ← `ALL SUITES PASSED`. وتحقق من حد الـCSS (`tests/css_budget.txt`). شغّل `node tests/dlv_sql.mjs` (pglite) ← ينجح.
- [ ] **الخطوة 4: بوابة موافقة 1.** اعرض على صاحب المشروع ملفات الـSQL، وانتظر موافقته الصريحة قبل أي تطبيق على الإنتاج. بعد الموافقة طبّقها بالترتيب (مزودين ثم طلبات)، وتأكد بـ`pg_policies` و`pg_proc` من وجودها.
- [ ] **الخطوة 5:** افتح PR وادمجه بعد نجاح CI (بموافقة صاحب المشروع). القسم يبقى مخفياً.
- [ ] **الخطوة 6: بوابة موافقة 2.** اختبار حقيقي بجهازين (مزود وزبون) بعد تشغيل المفتاح من شاشة الإدارة، وبعد نجاحه يقرر صاحب المشروع الإطلاق.

---

## مراجعة ذاتية
- **تغطية المواصفة:** الزبون (مهام 4 و5)، المزود (6)، الإدارة والمفتاح (7)، الأهداف الثلاثة (اختبارات الأرقام 1 إلى 6)، القيود (مهمة 8: عدم تكسير الاختبارات، الموافقة على الإنتاج، المفتاح المطفي)، ما ليس هدفاً (ما فيه دفع أو عمولة أو تتبع).
- **انحراف عن المواصفة (للتنبيه):** المواصفة ذكرت "يراسل المزود (نفس محادثة الخدمات)". محادثة الخدمات مربوطة بطلبات الفنيين (`sv_msg(p_sid ...)`)، فربطها بالطلبات الجديدة يحتاج تعديل دوالها. بالمرحلة الأولى استبدلتها بزري **اتصال** و**واتساب** على بطاقة الطلب (رقم المزود موجود بـ`wa`)، ويمكن إضافة المحادثة بمرحلة لاحقة.
- **اتساق الأسماء:** `dlv_order` و`dlv_status` و`dlv_cancel` و`dlv_rate` و`dlvOn` و`dlvCover` و`dlvOpen` و`dlvRank` و`dlvTotal` و`dlvSend` و`dlvSet` و`dlvPSave` موحّدة بكل المهام.
