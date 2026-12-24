import 'package:flutter/material.dart';
import '../core/i18n.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/api.dart';
import '../core/favs.dart';
import '../core/social.dart';
import '../core/theme.dart';
import 'home.dart';
import 'lang.dart';
import 'mine.dart';
import 'sections.dart';
import 'settings.dart';
import 'signup.dart';
import 'social_screens.dart';
import 'web_page.dart';
import 'stories.dart';
import 'saved.dart';
import 'post.dart';
import 'more_sections.dart';
import '../core/models.dart';
import 'package:url_launcher/url_launcher.dart';

class MeScreen extends StatelessWidget {
  const MeScreen({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
        stream: sb.auth.onAuthStateChange,
        builder: (context, _) => const _Account(),
      );
}

/// Site-style pieces of the profile page: white card, coloured icon rows.
Widget meCard(BuildContext context, Widget child, {EdgeInsets pad = const EdgeInsets.all(16)}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: pad,
    decoration: BoxDecoration(
      color: dark ? const Color(0xFF1C1C1C) : Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA)),
    ),
    child: child,
  );
}

Widget meRow(BuildContext context, IconData icon, Color c, String t, VoidCallback onTap, {bool last = false, Color? textColor}) => InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: Theme.of(context).dividerColor))),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: c, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(t.tr, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: textColor))),
          Icon(Icons.chevron_left, color: Theme.of(context).hintColor),
        ]),
      ),
    );

class LoginForm extends StatefulWidget {
  const LoginForm({super.key});
  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _id = TextEditingController(), _pw = TextEditingController();
  bool _busy = false, _hide = true;
  String? _err;

  Future<void> _go() async {
    if (_id.text.trim().isEmpty || _pw.text.isEmpty) return setState(() => _err = 'اكتب رقمك وكلمة السر');
    setState(() {
      _busy = true;
      _err = null;
    });
    final e = await Api.login(_id.text, _pw.text);
    if (e == null && mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    if (mounted) setState(() {
      _busy = false;
      _err = e;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('تسجيل الدخول'.tr)),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Center(child: Image.asset('assets/icon.png', width: 96)),
          const SizedBox(height: 24),
          TextField(
            controller: _id,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: 'رقم الموبايل'.tr, hintText: '07XXXXXXXXX', prefixIcon: Icon(Icons.phone_iphone)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pw,
            obscureText: _hide,
            onSubmitted: (_) => _go(),
            decoration: InputDecoration(
              labelText: 'كلمة السر'.tr,
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => _hide = !_hide)),
            ),
          ),
          if (_err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_err!, style: const TextStyle(color: Colors.redAccent))),
          const SizedBox(height: 20),
          FilledButton(onPressed: _busy ? null : _go, child: _busy ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : Text('دخول'.tr)),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SignupScreen())),
            child: Text('ما عندك حساب؟ سجّل هنا'.tr),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SignupScreen(reset: true))),
            child: Text('نسيت كلمة السر؟'.tr),
          ),
        ]),
      );
}

class _Account extends StatefulWidget {
  const _Account();
  @override
  State<_Account> createState() => _AccountState();
}

class _AccountState extends State<_Account> {
  @override
  void initState() {
    super.initState();
    if (Api.signedIn && Social.instance.me.isEmpty) Social.instance.loadMe().then((_) => Favs.instance.mergeAccount()).catchError((_) {});
    if (Api.signedIn) _stats();
  }

  int _v = 0, _c = 0;
  bool _ss = false;

  Future<void> _stats() async {
    try {
      sb.from('searches').select('id').eq('data->>u', Api.myPhone).limit(1).then((x) {
        if (mounted) setState(() => _ss = x.isNotEmpty);
      }).catchError((_) {});
      final r = await sb.rpc('my_stats');
      var v = 0, c = 0;
      for (final x in (r as List)) {
        final n = int.tryParse('${x['n30']}') ?? 0;
        if (x['k'] == 'v') v += n;
        if (x['k'] == 'c' || x['k'] == 'w') c += n;
      }
      if (mounted) setState(() => (_v = v, _c = c));
    } catch (_) {}
  }

  Widget _tile(String n, String t, IconData ic, List<int> g, VoidCallback tap) => Expanded(
        child: InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(22),
          child: Container(
            height: 120,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(g[0]), Color(g[1])]),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [const Spacer(), Icon(ic, color: Colors.white70, size: 26)]),
              const Spacer(),
              Text(n, style: GoogleFonts.notoKufiArabic(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, height: 1)),
              Text(t.tr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
            ]),
          ),
        ),
      );

  Widget _quick(IconData ic, String t, VoidCallback tap) => Expanded(
        child: Material(
          color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF262626) : const Color(0xFFE6E8EC),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: tap,
            child: SizedBox(
              height: 64,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(ic, size: 20),
                const SizedBox(width: 6),
                Flexible(child: Text(t, maxLines: 2, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
              ]),
            ),
          ),
        ),
      );

  Widget _group(String title, List<Widget> rows) => meCard(
        context,
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(children: [
              Container(width: 4, height: 20, decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 8),
              Text(title.tr, style: TextStyle(fontWeight: FontWeight.w800, color: Theme.of(context).hintColor, fontSize: 15)),
            ]),
          ),
          ...rows,
        ]),
        pad: EdgeInsets.zero,
      );

  @override
  Widget build(BuildContext context) {
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    void login() => push(const LoginForm());
    void needs(Widget w) => Api.signedIn ? push(w) : login();
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: Social.instance,
      builder: (context, _) {
        final s = Social.instance, on = Api.signedIn;
        return Scaffold(
          appBar: AppBar(
            toolbarHeight: 52,
            title: Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/icon.png', width: 28, height: 28)),
              const SizedBox(width: 7),
              Text('أجرلي'.tr, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: dark ? kYellow : const Color(0xFF7A6200))),
            ]),
            actions: [
              if (on) IconButton(icon: const Icon(Icons.notifications_outlined), onPressed: () => push(const NotifsScreen())),
              IconButton(
                onPressed: () => themeMode.value = dark ? ThemeMode.light : ThemeMode.dark,
                icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 20),
              ),
            ],
          ),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
            meCard(
              context,
              InkWell(
                onTap: on ? () => push(const EditProfileScreen()) : login,
                child: Row(children: [
                  on ? Avatar(s.photo, r: 44) : CircleAvatar(radius: 44, backgroundColor: dark ? const Color(0xFF2C2C2C) : const Color(0xFFECE9E0)),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(on ? (s.name.isEmpty ? 'حسابي' : s.name) : 'ضيف', style: GoogleFonts.notoKufiArabic(fontSize: 22, fontWeight: FontWeight.w800)),
                      Text(on ? s.phone : 'أنت تتصفح كضيف', style: TextStyle(color: Theme.of(context).hintColor, fontSize: 15)),
                      if (on) ...[
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                              backgroundColor: dark ? const Color(0xFF262626) : const Color(0xFFE6E8EC), foregroundColor: dark ? Colors.white : kBlack),
                          onPressed: () => push(const AddStoryScreen()),
                          icon: const Icon(Icons.add_box),
                          label: Text('أضف ستوري'.tr, style: const TextStyle(fontSize: 16)),
                        ),
                      ],
                    ]),
                  ),
                  if (on) Icon(Icons.edit_outlined, color: Theme.of(context).hintColor),
                ]),
              ),
              pad: const EdgeInsets.all(18),
            ),
            if (!on)
              meCard(
                context,
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('أنت تتصفح كضيف: تقدر تراسل المؤجرين بدون حساب، أما النشر فيحتاج حساب مؤجر'.tr,
                      style: TextStyle(color: Theme.of(context).hintColor, fontSize: 15, height: 1.6)),
                  const SizedBox(height: 14),
                  FilledButton(onPressed: login, child: Text('تسجيل الدخول / إنشاء حساب مؤجر'.tr, style: TextStyle(fontSize: 18))),
                ]),
              ),
            if (on) ...[
              Row(children: [
                _quick(Icons.favorite_border, '${'المفضلة'.tr} ${Favs.instance.ids.length}', () => push(const Scaffold(body: HomeScreen(favsOnly: true)))),
                const SizedBox(width: 10),
                _quick(Icons.person_outline, 'صفحتي'.tr, () => push(ProfileScreen(phone: s.phone))),
                const SizedBox(width: 10),
                _quick(Icons.edit_outlined, 'تعديل الملف'.tr, () => push(const EditProfileScreen())),
              ]),
              const SizedBox(height: 14),
              Builder(builder: (context) {
                final mine = Listings.instance.all.where((p) => p.owner == s.phone).toList();
                final ids = mine.map((p) => p.id).toSet();
                final fav = s.users.values.where((u) => ((u['fv'] as List?) ?? const []).any((x) => ids.contains('$x'))).length;
                return Column(children: [
                  Row(children: [
                    _tile('${mine.length}', 'إعلاناتي', Icons.home_outlined, const [0xFFFF9A3C, 0xFFF2662B], () => push(const MineScreen())),
                    const SizedBox(width: 12),
                    _tile('$_v', 'عدد المشاهدات', Icons.visibility_outlined, const [0xFF4FA3F7, 0xFF2266D6], () => push(const MineScreen())),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    _tile('$_c', 'اتصال وواتساب', Icons.call_outlined, const [0xFF4CC27A, 0xFF1E8E4E], () => push(const MineScreen())),
                    const SizedBox(width: 12),
                    _tile('$fav', 'أضافوها للمفضلة', Icons.favorite_border, const [0xFFF78FB3, 0xFFD94F8A], () => push(const MineScreen())),
                  ]),
                ]);
              }),
              const SizedBox(height: 16),
              Builder(builder: (context) {
                final mine = Listings.instance.all.where((p) => p.owner == s.phone).isNotEmpty;
                final ck = [
                  ('${s.me['photo'] ?? ''}'.isNotEmpty, 'أضف صورتك الشخصية', () => push(const EditProfileScreen())),
                  ('${s.me['un'] ?? ''}'.isNotEmpty, 'اختار اسم مستخدم', () => push(const EditProfileScreen())),
                  (mine, 'انشر أول إعلان', () => push(const PostScreen())),
                  (_ss, 'احفظ عملية بحث للتنبيهات', () => push(const SavedSearchesScreen())),
                ];
                final done = ck.where((x) => x.$1).length, nx = ck.where((x) => !x.$1).firstOrNull;
                return Card(
                  margin: const EdgeInsets.only(bottom: 14),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      SizedBox(
                        width: 58,
                        height: 58,
                        child: Stack(alignment: Alignment.center, children: [
                          SizedBox.expand(child: CircularProgressIndicator(value: done / 4, strokeWidth: 6, color: kYellow, backgroundColor: kYellow.withValues(alpha: .2))),
                          Text('${done * 25}%', style: const TextStyle(fontWeight: FontWeight.w800)),
                        ]),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('اكتمال ملفك'.tr, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                          Text((nx?.$2 ?? 'ملفك جاهز ويثق فيه المستأجرين').tr, style: TextStyle(color: Theme.of(context).hintColor)),
                        ]),
                      ),
                      if (nx != null) FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(80, 44)), onPressed: nx.$3, child: Text('أكمل'.tr)),
                    ]),
                  ),
                );
              }),
              _group('لأصحاب المحلات والخطوط', [
                meRow(context, Icons.local_shipping_outlined, const Color(0xFF2266D6), 'سجّل محلك للتوصيل (غاز، ماء…)', () => push(const ProviderJoinScreen())),
                meRow(context, Icons.place_outlined, const Color(0xFF22B07D), 'أضف محلك بـ 24 ساعة', () => push(const Places24Screen())),
                meRow(context, Icons.person_outline, const Color(0xFF8A4FD3), 'أضف خطك', () => push(const LinePostScreen()), last: true),
              ]),
              _group('إعلاناتي', [
                meRow(context, Icons.home_outlined, const Color(0xFF2266D6), 'إعلاناتي', () => push(const MineScreen())),
                meRow(context, Icons.chat_bubble_outline, const Color(0xFF22B07D), 'رسائل العقارات', () => push(const InboxScreen())),
                meRow(context, Icons.add_circle_outline, const Color(0xFF8A4FD3), 'أضف عقار', () => push(const PostScreen())),
                meRow(context, Icons.house_outlined, const Color(0xFFF2662B), 'طلبات السكن', () => push(const WantsScreen())),
                meRow(context, Icons.notifications_none, const Color(0xFF7A6200), 'طلباتي للسكن', () => push(WebPage(path: '?a=wmine', title: 'طلباتي للسكن'.tr))),
                meRow(context, Icons.person_outline, const Color(0xFF2266D6), 'طلبات العائلة الخاصة', () => push(WebPage(path: '?a=apps', title: 'طلبات العائلة الخاصة'.tr))),
                meRow(context, Icons.settings_outlined, const Color(0xFF22B07D), 'خدمات الصيانة والنقل', () => push(const ServicesScreen())),
                meRow(context, Icons.notifications_none, const Color(0xFF7A6200), 'الإشعارات', () => push(const NotifsScreen()), last: true),
              ]),
              _group('المحفظة والترويج', [
                meRow(context, Icons.account_balance_wallet_outlined, const Color(0xFF22B07D), 'محفظتي', () => push(WebPage(path: '?a=wal', title: 'محفظتي'.tr))),
                meRow(context, Icons.rocket_launch_outlined, const Color(0xFFF2662B), 'روّج إعلانك', () => push(WebPage(path: '?a=mine', title: 'روّج إعلانك'.tr)), last: true),
              ]),
              _group('مكافآت', [
                meRow(context, Icons.notifications_none, const Color(0xFF2266D6), 'عمليات البحث المحفوظة', () => push(const SavedSearchesScreen())),
                meRow(context, Icons.videocam_outlined, const Color(0xFF22B07D), 'تخفيض بالفيديو', () => push(WebPage(path: '?a=earn', title: 'تخفيض بالفيديو'.tr))),
                meRow(context, Icons.favorite_border, const Color(0xFF8A4FD3), 'ادعُ صديقاً', () {
                  final t = Uri.encodeComponent('${'جرّب تطبيق أجرلي'.tr}: https://ejari.site');
                  launchUrl(Uri.parse('https://wa.me/?text=$t'), mode: LaunchMode.externalApplication);
                }, last: true),
              ]),
            ],
            meCard(
              context,
              Column(children: [
                meRow(context, Icons.settings_outlined, const Color(0xFF7A6200), 'الإعدادات', () => needs(const SettingsScreen())),
                meRow(context, Icons.translate, const Color(0xFF14858F), 'اللغة'.tr, () => push(const LangScreen(fromSettings: true))),
                if (!on) meRow(context, Icons.favorite_border, const Color(0xFF2266D6), 'المفضلة', () => push(const Scaffold(body: HomeScreen(favsOnly: true)))),
                meRow(context, Icons.apps, const Color(0xFF14858F), 'كل الأقسام', () => push(const SectionsScreen())),
                meRow(context, Icons.call_outlined, const Color(0xFF22B07D), 'اتصل بنا', () => needs(const ChatScreen(threadKey: 'support'))),
                meRow(context, Icons.mode_comment_outlined, const Color(0xFF8A4FD3), 'اقتراحات وشكاوي', () => needs(const ChatScreen(threadKey: 'support'))),
                meRow(context, Icons.info_outline, const Color(0xFFF2662B), 'حول أجرلي', () => push(WebPage(path: 'about.html', title: 'حول أجرلي'.tr)),
                    last: true),
              ]),
              pad: EdgeInsets.zero,
            ),
            if (on)
              SizedBox(
                height: 56,
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                      backgroundColor: dark ? const Color(0xFF262626) : const Color(0xFFE6E8EC),
                      foregroundColor: dark ? Colors.white : kBlack,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  onPressed: () async {
                    await Api.logout();
                    Social.instance.clear();
                  },
                  icon: const Icon(Icons.logout),
                  label: Text('خروج'.tr, style: const TextStyle(fontSize: 18)),
                ),
              ),
            const SizedBox(height: 24),
            Center(child: Text('© جميع الحقوق محفوظة لشركة أجرلي'.tr, style: TextStyle(color: Theme.of(context).hintColor))),
          ]),
        );
      },
    );
  }
}
