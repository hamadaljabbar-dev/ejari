import 'package:cached_network_image/cached_network_image.dart';
import 'package:app_links/app_links.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'core/applock.dart';
import 'core/fx.dart';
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
  Social.instance.onIncoming = _banner;
  if (Api.signedIn) Social.instance.startLive().catchError((_) {});
  Api.onSignIn = () {
    Social.instance.loadMe().then((_) => Favs.instance.mergeAccount()).catchError((_) {});
    Social.instance.startLive().catchError((_) {});
  };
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
    Fx.tap();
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
    // As the site's nav: 11px labels, 24px icons, a 3px bar over the active tab, the add button in yellow.
    final on = dark ? kYellow : const Color(0xFF7A6200);
    final off = dark ? const Color(0xFF9DA7B8) : const Color(0xFF6B7280);
    final addC = dark ? kYellow : const Color(0xFFD9B600);
    Widget item(int i, IconData icon, String label, {bool add = false, Widget? custom}) {
      final sel = _tab == i, c = add ? addC : (sel ? on : off);
      return Expanded(
        child: InkResponse(
          onTap: () => _tap(i),
          child: Stack(alignment: Alignment.topCenter, children: [
            if (sel)
              FractionallySizedBox(
                widthFactor: .44,
                child: Container(
                  height: 3,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [kYellow, Color(0xFFD9B600)]),
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(3)),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                AnimatedSlide(
                  offset: Offset(0, sel ? -.08 : 0),
                  duration: const Duration(milliseconds: 250),
                  child: AnimatedScale(scale: sel ? 1.12 : 1, duration: const Duration(milliseconds: 250), child: custom ?? Icon(icon, size: 24, color: c)),
                ),
                const SizedBox(height: 2),
                Text(label.tr, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: c)),
              ]),
            ),
          ]),
        ),
      );
    }

    final photo = Api.signedIn && '${Social.instance.me['photo'] ?? ''}'.startsWith('https:') ? '${Social.instance.me['photo']}' : '';
    final nm = Api.signedIn ? '${Social.instance.me['name'] ?? ''}'.trim() : '', name = nm.isEmpty ? '' : nm.substring(0, 1);
    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _tab == 4 ? 2 : (_tab == 3 ? 1 : 0), children: [
        const HomeScreen(),
        _tab == 3 ? const InboxScreen(tab: true) : const SizedBox(),
        const MeScreen(),
      ]),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          border: Border(top: BorderSide(color: dark ? const Color(0x1AFFFFFF) : const Color(0x1A000000))),
        ),
        child: SafeArea(
              top: false,
              child: SizedBox(
                height: 58,
                child: Row(children: [
                  item(0, Icons.home_outlined, 'الرئيسية'),
                  item(1, Icons.smart_display_outlined, 'ريلز'),
                  item(2, Icons.add_circle_outline, 'أضف', add: true),
                  item(3, Icons.chat_bubble_outline, 'الرسائل',
                      custom: ListenableBuilder(
                        listenable: Social.instance,
                        builder: (_, __) {
                          final n = Social.instance.unread;
                          return Badge(
                            isLabelVisible: n > 0,
                            backgroundColor: const Color(0xFFE53935),
                            label: Text(n > 99 ? '99+' : '$n', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
                            child: Icon(Icons.chat_bubble_outline, size: 24, color: _tab == 3 ? on : off),
                          );
                        },
                      )),
                  item(4, Icons.person_outline, 'ملفي',
                      custom: photo.isEmpty && name.isEmpty
                          ? null
                          : Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF2A2A2A),
                                image: photo.isEmpty ? null : DecorationImage(image: CachedNetworkImageProvider(photo), fit: BoxFit.cover),
                                boxShadow: [
                                  BoxShadow(color: _tab == 4 ? kYellow : const Color(0x669DA7B8), spreadRadius: 2),
                                  if (_tab == 4) const BoxShadow(color: Color(0x88F5B800), blurRadius: 10, spreadRadius: 2),
                                ],
                              ),
                              child: photo.isEmpty ? Text(name, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)) : null,
                            )),
                ]),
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

/// A small banner that drops from the top when a message arrives on another screen; a tap opens the chat.
OverlayEntry? _bn;
void _banner(String key, String from, String text) {
  final o = navKey.currentState?.overlay;
  if (o == null) return;
  _bn?.remove();
  final s = Social.instance, name = from == 'support' ? 'خدمة العملاء'.tr : s.nameOf(from);
  late OverlayEntry e;
  void close() {
    if (_bn == e) _bn = null;
    if (e.mounted) e.remove();
  }

  e = OverlayEntry(
    builder: (c) => Positioned(
      top: MediaQuery.paddingOf(c).top + 8,
      left: 12,
      right: 12,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: -1, end: 0),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutBack,
        builder: (_, t, child) => Transform.translate(offset: Offset(0, t * 90), child: child),
        child: Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(18),
          color: Theme.of(c).brightness == Brightness.dark ? const Color(0xFF242424) : Colors.white,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              close();
              navKey.currentState?.push(MaterialPageRoute(builder: (_) => ChatScreen(threadKey: key)));
            },
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                from == 'support' ? const CircleAvatar(backgroundColor: kYellow, child: Icon(Icons.support_agent, color: kBlack)) : Avatar(s.photoOf(from), r: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
                const Icon(Icons.chevron_left),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
  _bn = e;
  o.insert(e);
  Future.delayed(const Duration(seconds: 4), close);
}
