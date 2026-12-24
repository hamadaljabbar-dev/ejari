import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

// Same backend as ejari.site: the public anon key is already shipped in the web app.
const kSbUrl = 'https://ekwbasxspwqynfelyhkr.supabase.co';
const kSbKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImVrd2Jhc3hzcHdxeW5mZWx5aGtyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUyMDczMzAsImV4cCI6MjExMDc4MzMzMH0.aZP-buku2UZ5Lo6td7wqOkHHIe26xSAOiXxbOFQR6WM';

SupabaseClient get sb => Supabase.instance.client;

class Api {
  static Future<void> init() => Supabase.initialize(url: kSbUrl, anonKey: kSbKey);

  static bool get signedIn => sb.auth.currentSession != null;

  /// Calls the ejari-auth edge function, like fn() in index.html. Returns the decoded body;
  /// errors come back as {'error': code}.
  static Future<Map<String, dynamic>> fn(String action, [Map<String, dynamic>? body]) async {
    final tok = sb.auth.currentSession?.accessToken ?? kSbKey;
    try {
      final r = await http.post(Uri.parse('$kSbUrl/functions/v1/ejari-auth'),
          headers: {'Content-Type': 'application/json', 'apikey': kSbKey, 'Authorization': 'Bearer $tok'},
          body: jsonEncode({'action': action, 'ts': '', ...?body}));
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      return j is Map<String, dynamic> ? j : {'error': 'network'};
    } catch (_) {
      return {'error': 'network'};
    }
  }

  /// Phone (or username) + password sign-in; the server returns a Supabase session.
  static Future<String?> login(String id, String pw) async {
    final r = await fn('login', {'id': id.trim(), 'pw': pw, 'app': 'user'});
    if (r['error'] != null) return errMsg(r['error'].toString());
    final s = r['session'];
    if (s is! Map || s['refresh_token'] == null) return errMsg('network');
    await sb.auth.setSession(s['refresh_token'] as String);
    return null;
  }

  static Future<void> logout() => sb.auth.signOut();

  static Future<List<Prop>> props() async {
    final out = <Prop>[];
    for (var f = 0;; f += 1000) {
      final rows = await sb.from('props_public').select('id,data').order('id').range(f, f + 999);
      for (final r in rows) {
        final d = r['data'];
        if (d is Map<String, dynamic>) out.add(Prop.fromJson(d));
      }
      if (rows.length < 1000) break;
    }
    return out.where((p) => p.visible).toList()..sort((a, b) => b.sortKey.compareTo(a.sortKey));
  }

  static Future<void> savePushToken(String token) async {
    if (!signedIn) return;
    try {
      await sb.rpc('push_save', params: {
        'p_sub': {'endpoint': 'https://fcm.googleapis.com/v1/token/$token', 'keys': {'p256dh': 'fcm', 'auth': 'fcm'}, 'app': ''}
      });
    } catch (_) {}
  }

  static String errMsg(String e) => const {
        'bad_login': 'الرقم أو كلمة السر غلط',
        'locked': 'محاولات كثيرة. انتظر شوية وجرّب مرة ثانية',
        'banned': 'هذا الحساب موقوف. تواصل ويّا خدمة العملاء',
        'bot': 'تعذر التحقق. جرّب مرة ثانية',
        'network': 'ماكو اتصال بالإنترنت أو السيرفر ما يرد',
      }[e] ??
      'صار خطأ ($e)';
}
