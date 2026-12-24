import 'package:app_links/app_links.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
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
        home: L.chosen ? const Root() : const LangScreen(),
      ));
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  int _tab = 0; // 0 home, 3 profile (reels and add open on top, like the site)

  void _tap(int i) {
    if (i == 1) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReelsScreen()));
      return;
    }
    if (i == 2) {
      if (!Api.signedIn) {
        setState(() => _tab = 3);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('سجّل دخولك حتى تنشر إعلان'.tr)));
        return;
      }
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PostScreen()));
      return;
    }
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final on = dark ? kYellow : const Color(0xFF7A6200);
    final off = dark ? const Color(0xFF9DA7B8) : const Color(0xFF5C636E);
    Widget item(int i, IconData icon, String label, {bool add = false}) {
      final sel = _tab == i;
      return Expanded(
        child: InkResponse(
          onTap: () => _tap(i),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: add ? 30 : 26, color: add ? on : (sel ? on : off)),
            const SizedBox(height: 2),
            Text(label.tr, style: TextStyle(fontSize: 12, fontWeight: sel || add ? FontWeight.w700 : FontWeight.w500, color: add ? on : (sel ? on : off))),
          ]),
        ),
      );
    }

    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _tab == 3 ? 1 : 0, children: const [HomeScreen(), MeScreen()]),
      bottomNavigationBar: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            decoration: BoxDecoration(
              color: dark ? const Color(0xE6141414) : const Color(0xE6FFFFFF),
              border: Border(top: BorderSide(color: dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA))),
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: 64,
                child: Row(children: [
                  item(0, _tab == 0 ? Icons.home : Icons.home_outlined, 'الرئيسية'),
                  item(1, Icons.smart_display_outlined, 'ريلز'),
                  item(2, Icons.add_circle_outline, 'أضف', add: true),
                  item(3, _tab == 3 ? Icons.person : Icons.person_outline, 'ملفي'),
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
