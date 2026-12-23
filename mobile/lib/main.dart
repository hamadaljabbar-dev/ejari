import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app_links/app_links.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

const kHome = 'https://ejari.site/?src=play';
const kHost = 'ejari.site';
const kYellow = Color(0xFFF5B800);

void main() {
  final b = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: b);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: kYellow,
  ));
  runApp(const AjarliApp());
}

class AjarliApp extends StatelessWidget {
  const AjarliApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'أجرلي',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: kYellow, useMaterial3: true),
        home: const Shell(),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late final WebViewController _c;
  bool _loading = true;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setUserAgent(null)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: _onNav,
        onPageFinished: (_) {
          FlutterNativeSplash.remove();
          _sendToken();
          setState(() => _loading = false);
        },
        onWebResourceError: (e) {
          if (e.isForMainFrame ?? true) {
            FlutterNativeSplash.remove();
            setState(() => _offline = true);
          }
        },
      ))
      ..loadRequest(Uri.parse(kHome));
    final links = AppLinks();
    links.getInitialLink().then((u) { if (u != null) _open(u); });
    links.uriLinkStream.listen(_open);
    _push();
    final p = _c.platform;
    if (p is AndroidWebViewController) {
      p.setMediaPlaybackRequiresUserGesture(false);
      p.setOnShowFileSelector(_pickFiles);
      p.setGeolocationPermissionsPromptCallbacks(
        onShowPrompt: (req) async {
          final s = await Permission.locationWhenInUse.request();
          return GeolocationPermissionsResponse(allow: s.isGranted, retain: true);
        },
      );
      p.setOnPlatformPermissionRequest((req) async {
        final want = <Permission>[];
        for (final t in req.types) {
          if (t == WebViewPermissionResourceType.camera) want.add(Permission.camera);
          if (t == WebViewPermissionResourceType.microphone) want.add(Permission.microphone);
        }
        final r = await want.request();
        r.values.every((s) => s.isGranted) ? req.grant() : req.deny();
      });
    }
  }

  // Links outside the site (phone, WhatsApp, maps, payment pages) open in their own apps.
  NavigationDecision _onNav(NavigationRequest r) {
    final u = Uri.tryParse(r.url);
    if (u == null) return NavigationDecision.prevent;
    if ((u.scheme == 'https' || u.scheme == 'http') && (u.host == kHost || u.host.endsWith('.$kHost') || u.host.endsWith('.supabase.co'))) {
      return NavigationDecision.navigate;
    }
    if (u.scheme == 'about' || u.scheme == 'data' || u.scheme == 'blob') return NavigationDecision.navigate;
    launchUrl(u, mode: LaunchMode.externalApplication);
    return NavigationDecision.prevent;
  }

  Future<List<String>> _pickFiles(FileSelectorParams p) async {
    final types = p.acceptTypes.join(',');
    final video = types.contains('video');
    final image = types.contains('image');
    final type = video && !image ? FileType.video : image && !video ? FileType.image : (video && image ? FileType.media : FileType.any);
    if (p.mode == FileSelectorMode.openMultiple) {
      final r = await FilePicker.pickFiles(type: type);
      return r.map((f) => f.uri.toString()).toList();
    }
    final f = await FilePicker.pickFile(type: type);
    return f == null ? [] : [f.uri.toString()];
  }

  String? _token;

  // Push works only when the build has google-services.json; without it this does nothing.
  Future<void> _push() async {
    try {
      await Firebase.initializeApp();
      final m = FirebaseMessaging.instance;
      await m.requestPermission();
      _token = await m.getToken();
      m.onTokenRefresh.listen((t) { _token = t; _sendToken(); });
      _sendToken();
      final first = await m.getInitialMessage();
      if (first != null) _openPush(first);
      FirebaseMessaging.onMessageOpenedApp.listen(_openPush);
    } catch (_) {}
  }

  // The site saves the token for the signed-in account (window.ejariFcm in index.html).
  void _sendToken() {
    final t = _token;
    if (t == null) return;
    _c.runJavaScript("window.__fcm='${t.replaceAll("'", "")}';window.ejariFcm&&window.ejariFcm()");
  }

  void _openPush(RemoteMessage m) {
    final u = m.data['url'];
    if (u is String && u.isNotEmpty) _open(Uri.parse('https://$kHost/').resolve(u));
  }

  void _open(Uri u) {
    if (u.host != kHost) return;
    final q = Map<String, String>.from(u.queryParameters)..['src'] = 'play';
    _c.loadRequest(u.replace(queryParameters: q));
  }

  Future<void> _back(bool didPop, Object? _) async {
    if (didPop) return;
    if (await _c.canGoBack()) {
      _c.goBack();
    } else {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: _back,
        child: Scaffold(
          backgroundColor: Colors.white,
          body: SafeArea(
            bottom: false,
            child: _offline
                ? _OfflineView(onRetry: () {
                    setState(() {
                      _offline = false;
                      _loading = true;
                    });
                    _c.reload();
                  })
                : Stack(children: [
                    WebViewWidget(controller: _c),
                    if (_loading) const LinearProgressIndicator(color: kYellow, backgroundColor: Colors.transparent),
                  ]),
          ),
        ),
      );
}

class _OfflineView extends StatelessWidget {
  const _OfflineView({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.wifi_off_rounded, size: 56, color: Color(0xFF111111)),
              const SizedBox(height: 12),
              const Text('ماكو إنترنت', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text('تأكد من الاتصال وجرّب مرة ثانية', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: kYellow, foregroundColor: const Color(0xFF111111)),
                onPressed: onRetry,
                child: const Text('جرّب مرة ثانية'),
              ),
            ]),
          ),
        ),
      );
}
