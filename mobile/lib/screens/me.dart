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
  }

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
            if (on)
              meCard(
                context,
                Column(children: [
                  meRow(context, Icons.storefront_outlined, const Color(0xFF7A6200), 'صفحتي', () => push(ProfileScreen(phone: s.phone))),
                  meRow(context, Icons.list_alt, const Color(0xFF2266D6), 'إعلاناتي', () => push(const MineScreen())),
                  meRow(context, Icons.chat_bubble_outline, const Color(0xFF22B07D), 'الرسائل', () => push(const InboxScreen())),
                  meRow(context, Icons.notifications_outlined, const Color(0xFFF2662B), 'الإشعارات', () => push(const NotifsScreen()), last: true),
                ]),
                pad: EdgeInsets.zero,
              ),
            meCard(
              context,
              Column(children: [
                meRow(context, Icons.settings_outlined, const Color(0xFF7A6200), 'الإعدادات', () => needs(const SettingsScreen())),
                meRow(context, Icons.translate, const Color(0xFF14858F), 'اللغة'.tr, () => push(const LangScreen(fromSettings: true))),
                meRow(context, Icons.favorite_border, const Color(0xFF2266D6), 'المفضلة', () => push(const Scaffold(body: HomeScreen(favsOnly: true)))),
                meRow(context, Icons.apps, const Color(0xFF14858F), 'كل الأقسام', () => push(const SectionsScreen())),
                meRow(context, Icons.call_outlined, const Color(0xFF22B07D), 'اتصل بنا', () => needs(const ChatScreen(threadKey: 'support'))),
                meRow(context, Icons.mode_comment_outlined, const Color(0xFF8A4FD3), 'اقتراحات وشكاوي', () => needs(const ChatScreen(threadKey: 'support'))),
                meRow(context, Icons.info_outline, const Color(0xFFF2662B), 'حول أجرلي', () => push(WebPage(path: 'about.html', title: 'حول أجرلي'.tr)),
                    last: !on),
                if (on)
                  meRow(context, Icons.logout, Colors.redAccent, 'تسجيل الخروج', () async {
                    await Api.logout();
                    Social.instance.clear();
                  }, last: true, textColor: Colors.redAccent),
              ]),
              pad: EdgeInsets.zero,
            ),
            const SizedBox(height: 24),
            Center(child: Text('© جميع الحقوق محفوظة لشركة أجرلي'.tr, style: TextStyle(color: Theme.of(context).hintColor))),
          ]),
        );
      },
    );
  }
}
