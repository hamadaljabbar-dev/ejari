import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

const kHost = 'ejari.site';

/// A section of ejari.site shown inside the app, for parts not rebuilt in Flutter yet.
class WebPage extends StatefulWidget {
  final String path; // e.g. '?a=add'
  final String title;
  final String js; // run once the page has loaded
  const WebPage({super.key, required this.path, required this.title, this.js = ''});
  @override
  State<WebPage> createState() => _WebPageState();
}

class _WebPageState extends State<WebPage> {
  late final WebViewController _c;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final sep = widget.path.contains('?') ? '&' : '?';
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) {
          final u = Uri.parse(r.url);
          if (u.host.endsWith(kHost) || u.host.endsWith('supabase.co') || u.host.endsWith('cloudflare.com')) {
            return NavigationDecision.navigate;
          }
          launchUrl(u, mode: LaunchMode.externalApplication);
          return NavigationDecision.prevent;
        },
        onPageFinished: (_) {
          // This build is not the Play one: drop the site's store mode so payments show.
          _c.runJavaScript("try{if(localStorage.getItem('ejari_src')==='play'){localStorage.removeItem('ejari_src');location.reload()}}catch(_){}");
          if (widget.js.isNotEmpty) Future.delayed(const Duration(milliseconds: 900), () => _c.runJavaScript(widget.js));
          if (mounted) setState(() => _loading = false);
        },
      ))
      ..loadRequest(Uri.parse('https://$kHost/${widget.path}${sep}src=app'));
    final p = _c.platform;
    if (p is AndroidWebViewController) {
      p.setMediaPlaybackRequiresUserGesture(false);
      p.setOnShowFileSelector(_pick);
      p.setGeolocationPermissionsPromptCallbacks(onShowPrompt: (req) async {
        final ok = await Permission.locationWhenInUse.request().isGranted;
        return GeolocationPermissionsResponse(allow: ok, retain: true);
      });
      p.setOnPlatformPermissionRequest((req) async {
        final want = <Permission>[
          if (req.types.contains(WebViewPermissionResourceType.camera)) Permission.camera,
          if (req.types.contains(WebViewPermissionResourceType.microphone)) Permission.microphone,
        ];
        final st = await want.request();
        st.values.every((s) => s.isGranted) ? req.grant() : req.deny();
      });
    }
  }

  Future<List<String>> _pick(FileSelectorParams p) async {
    final types = p.acceptTypes.join(',');
    final video = types.contains('video'), image = types.contains('image');
    final type = video && !image ? FileType.video : image && !video ? FileType.image : (video && image ? FileType.media : FileType.any);
    if (p.mode == FileSelectorMode.openMultiple) {
      final r = await FilePicker.pickFiles(type: type);
      return r.map((f) => f.uri.toString()).toList();
    }
    final f = await FilePicker.pickFile(type: type);
    return f == null ? [] : [f.uri.toString()];
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, _) async {
          if (did) return;
          if (await _c.canGoBack()) {
            _c.goBack();
          } else if (context.mounted) {
            Navigator.of(context).pop();
          }
        },
        child: Scaffold(
          appBar: AppBar(title: Text(widget.title)),
          body: Stack(children: [
            WebViewWidget(controller: _c),
            if (_loading) const LinearProgressIndicator(),
          ]),
        ),
      );
}
