import 'package:app_links/app_links.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'core/applock.dart';
import 'core/i18n.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

import 'core/api.dart';
import 'core/favs.dart';
import 'core/theme.dart';
import 'screens/detail.dart';
import 'screens/home.dart';
import 'screens/lang.dart';
import 'screens/stories.dart';
import 'screens/me.dart';
import 'screens/post.dart';
import 'screens/settings.dart';
import 'core/social.dart';
import 'screens/web_page.dart';
import 'screens/social_screens.dart';
import 'screens/sections.dart';
import 'screens/more_sections.dart';
import 'package:google_fonts/google_fonts.dart';

final navKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  final b = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: b);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  await Future.wait([Api.init(), Favs.instance.load(), loadThemeMode(), L.init()]);
  if (Api.signedIn) Social.instance.loadMe().then((_) => Favs.instance.mergeAccount()).catchError((_) {});
  Api.onSignIn = () => Social.instance.loadMe().then((_) => Favs.instance.mergeAccount()).catchError((_) {});
  Social.instance.loadUsers().catchError((_) {});
  home = () => const Root();
  runApp(const AjarliApp());
  FlutterNativeSplash.remove();
  _push();
  _links();
}

class AjarliApp extends StatelessWidget {
  const AjarliApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([themeMode, L.lang]),
      builder: (_, __) => MaterialApp(
        key: ValueKey(L.lang.value),
        themeMode: themeMode.value,
        title: 'أجرلي'.tr,
        navigatorKey: navKey,
        debugShowCheckedModeBanner: false,
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        locale: Locale(L.lang.value == 'ku' ? 'ar' : L.lang.value),
        supportedLocales: const [Locale('ar'), Locale('tr'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: L.chosen ? const LockGate(child: Root()) : const LangScreen(),
      ));
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  int _tab = 0; // 0 home, 3 messages, 4 profile (reels and add open on top, like the site)

  void _go(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  Future<void> _add() async {
    if (!Api.signedIn) {
      setState(() => _tab = 4);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('سجّل دخولك حتى تنشر إعلان'.tr)));
      return;
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final w = await showModalBottomSheet<Widget>(
      context: context,
      showDragHandle: true,
      builder: (c) {
        Widget opt(String emoji, IconData? icon, String t, String sub, Widget to, {bool main = false}) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: main ? kYellow : (dark ? const Color(0xFF1F1F1F) : const Color(0xFFF1F1F1)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20), side: BorderSide(color: main ? kYellow : (dark ? const Color(0xFF2E2E2E) : const Color(0xFFDADADA)))),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => Navigator.pop(c, to),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      Container(
                        width: 56,
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            color: main ? const Color(0xFFDDA600) : (dark ? const Color(0xFF2A2A2A) : Colors.white), borderRadius: BorderRadius.circular(14)),
                        child: icon != null ? Icon(icon, color: kBlack, size: 28) : Text(emoji, style: const TextStyle(fontSize: 28)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t.tr, style: GoogleFonts.notoKufiArabic(fontSize: 18, fontWeight: FontWeight.w800, color: main ? kBlack : null)),
                          Text(sub.tr, style: TextStyle(fontSize: 15, color: main ? kBlack : Theme.of(c).hintColor)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('شنو تريد تنشر؟'.tr, style: GoogleFonts.notoKufiArabic(fontSize: 22, fontWeight: FontWeight.w800))),
                IconButton.filledTonal(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)),
              ]),
              const SizedBox(height: 14),
              opt('', Icons.home_outlined, 'أنشر عقار', 'للمؤجر والمكتب العقاري', const PostScreen(), main: true),
              opt('🚗', null, 'أنشر سيارة', 'بيع سيارتك بقسم السيارات', const CarPostScreen()),
              opt('🛒', null, 'أبيع غرض مستعمل', 'انشر غرضك بسوق الجمعة', const MarketPostScreen()),
              opt('🔎', null, 'أدوّر على سكن', 'انشر طلبك والمؤجرين يتواصلون وياك', const WantsScreen()),
            ]),
          ),
        );
      },
    );
    if (w != null) _go(w);
  }

  void _tap(int i) {
    if (i == 1) return _go(const ReelsScreen());
    if (i == 2) {
      _add();
      return;
    }
    if (i == 3 && !Api.signedIn) {
      setState(() => _tab = 4);
      return;
    }
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final on = dark ? kYellow : const Color(0xFF7A6200);
    final off = dark ? const Color(0xFF9DA7B8) : const Color(0xFF5C636E);
    Widget item(int i, IconData icon, String label, {bool add = false, Widget? custom}) {
      final sel = _tab == i;
      return Expanded(
        child: InkResponse(
          onTap: () => _tap(i),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 52, height: 4, decoration: BoxDecoration(color: sel ? kYellow : Colors.transparent, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 6),
            custom ?? Icon(icon, size: add ? 34 : 27, color: add ? const Color(0xFFDDA600) : (sel ? on : off)),
            const SizedBox(height: 2),
            Text(label.tr,
                style: TextStyle(fontSize: 13, fontWeight: sel || add ? FontWeight.w700 : FontWeight.w500, color: add ? const Color(0xFFDDA600) : (sel ? on : off))),
          ]),
        ),
      );
    }

    final photo = '${Social.instance.me['photo'] ?? ''}';
    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _tab == 4 ? 2 : (_tab == 3 ? 1 : 0), children: [
        const HomeScreen(),
        _tab == 3 ? const InboxScreen(tab: true) : const SizedBox(),
        const MeScreen(),
      ]),
      bottomNavigationBar: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            decoration: BoxDecoration(
              color: dark ? const Color(0xE6141414) : const Color(0xF2FFFFFF),
              border: Border(top: BorderSide(color: dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA))),
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: 74,
                child: Row(children: [
                  item(0, Icons.home_outlined, 'الرئيسية'),
                  item(1, Icons.smart_display_outlined, 'ريلز'),
                  item(2, Icons.add_circle_outline, 'أضف', add: true),
                  item(3, Icons.chat_bubble_outline, 'الرسائل'),
                  item(4, Icons.person_outline, 'ملفي',
                      custom: photo.isEmpty
                          ? null
                          : Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _tab == 4 ? kYellow : Colors.grey.shade400, width: 2)),
                              child: Avatar(photo, r: 14),
                            )),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens an ejari.site link: a listing natively, anything else in the web section.
void openLink(Uri u) {
  final nav = navKey.currentState;
  if (nav == null || !u.host.endsWith(kHost)) return;
  final pid = u.queryParameters['p'];
  if (pid != null) {
    final p = Listings.instance.all.where((e) => e.id == pid);
    if (p.isNotEmpty) {
      nav.push(MaterialPageRoute(builder: (_) => DetailScreen(p.first)));
      return;
    }
  }
  final path = u.hasQuery ? '?${u.query}' : '';
  nav.push(MaterialPageRoute(builder: (_) => WebPage(path: path, title: 'أجرلي'.tr)));
}

Future<void> _links() async {
  final l = AppLinks();
  final first = await l.getInitialLink();
  if (first != null) {
    if (Listings.instance.all.isEmpty) await Listings.instance.load();
    openLink(first);
  }
  l.uriLinkStream.listen(openLink);
}

Future<void> _push() async {
  try {
    await Firebase.initializeApp();
    final m = FirebaseMessaging.instance;
    await m.requestPermission();
    final t = await m.getToken();
    if (t != null) await Api.savePushToken(t);
    sb.auth.onAuthStateChange.listen((s) async {
      final tok = await m.getToken();
      if (tok != null && s.session != null) Api.savePushToken(tok);
    });
    m.onTokenRefresh.listen(Api.savePushToken);
    void open(RemoteMessage r) {
      final u = r.data['url'];
      if (u is String) openLink(Uri.parse('https://$kHost/').resolve(u));
    }

    final init = await m.getInitialMessage();
    if (init != null) open(init);
    FirebaseMessaging.onMessageOpenedApp.listen(open);
  } catch (_) {}
}
