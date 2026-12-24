import 'package:app_links/app_links.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

import 'core/api.dart';
import 'core/favs.dart';
import 'core/theme.dart';
import 'screens/detail.dart';
import 'screens/home.dart';
import 'screens/me.dart';
import 'screens/post.dart';
import 'screens/sections.dart';
import 'screens/settings.dart';
import 'core/social.dart';
import 'screens/web_page.dart';

final navKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  final b = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: b);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  await Future.wait([Api.init(), Favs.instance.load(), loadThemeMode()]);
  if (Api.signedIn) Social.instance.loadMe().then((_) => Favs.instance.mergeAccount()).catchError((_) {});
  Api.onSignIn = () => Social.instance.loadMe().then((_) => Favs.instance.mergeAccount()).catchError((_) {});
  Social.instance.loadUsers().catchError((_) {});
  runApp(const AjarliApp());
  FlutterNativeSplash.remove();
  _push();
  _links();
}

class AjarliApp extends StatelessWidget {
  const AjarliApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: themeMode,
      builder: (_, mode, __) => MaterialApp(
        themeMode: mode,
        title: 'أجرلي',
        navigatorKey: navKey,
        debugShowCheckedModeBanner: false,
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const Root(),
      ));
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  int _tab = 0;
  static const _pages = [HomeScreen(), SectionsScreen(), HomeScreen(favsOnly: true), MeScreen()];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _tab, children: _pages),
        floatingActionButton: _tab == 1 ? null : FloatingActionButton.extended(
          backgroundColor: kYellow,
          foregroundColor: kBlack,
          icon: const Icon(Icons.add),
          label: const Text('أضف إعلان', style: TextStyle(fontWeight: FontWeight.w700)),
          onPressed: () {
            if (!Api.signedIn) {
              setState(() => _tab = 3);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('سجّل دخولك حتى تنشر إعلان')));
              return;
            }
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PostScreen()));
          },
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
            NavigationDestination(icon: Icon(Icons.apps_outlined), selectedIcon: Icon(Icons.apps), label: 'الأقسام'),
            NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: 'المفضلة'),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'حسابي'),
          ],
        ),
      );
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
  nav.push(MaterialPageRoute(builder: (_) => WebPage(path: path, title: 'أجرلي')));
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
