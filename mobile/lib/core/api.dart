import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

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

  /// Set by the app to load the profile after a sign-in.
  static void Function()? onSignIn;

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
    onSignIn?.call();
    return null;
  }

  /// Uses a returned session (signup) the same way login does.
  static Future<String?> useSession(Map<String, dynamic> r) async {
    if (r['error'] != null) return errMsg(r['error'].toString());
    final s = r['session'];
    if (s is! Map || s['refresh_token'] == null) return errMsg('network');
    await sb.auth.setSession(s['refresh_token'] as String);
    onSignIn?.call();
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
    out.sort((a, b) => b.sortKey.compareTo(a.sortKey));
    return out;
  }

  /// The account's phone: the server signs users in as <phone>@<domain>.
  static String get myPhone => phoneOf(sb.auth.currentUser?.email);
  static String phoneOf(String? email) => (email ?? '').split('@').first;

  static String get myId => sb.auth.currentUser?.id ?? '';

  /// Uploads a photo or video and returns its public URL. Tries the site's R2 endpoint first,
  /// then Supabase storage, like stUp() on the web.
  static Future<String> upload(Uint8List bytes, String ext, String type) async {
    final path = '$myId/${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(1 << 30).toRadixString(36)}.$ext';
    final tok = sb.auth.currentSession?.accessToken ?? '';
    try {
      final r = await http.post(Uri.parse('https://ejari.site/api/up?b=media&p=${Uri.encodeComponent(path)}'),
          headers: {'Authorization': 'Bearer $tok', 'Content-Type': type}, body: bytes);
      if (r.statusCode >= 200 && r.statusCode < 300) return 'https://media.ejari.site/$path';
    } catch (_) {}
    await sb.storage.from('media').uploadBinary(path, bytes,
        fileOptions: FileOptions(contentType: type, cacheControl: '31536000'));
    return sb.storage.from('media').getPublicUrl(path);
  }

  /// Private upload (ID photo, profile picture) to [bucket]; returns the stored path, not a URL.
  static Future<String> uploadPrivate(String bucket, Uint8List bytes) async {
    final path = '$myId/${DateTime.now().millisecondsSinceEpoch}.jpg';
    final tok = sb.auth.currentSession?.accessToken ?? '';
    try {
      final r = await http.post(Uri.parse('https://ejari.site/api/up?b=$bucket&p=${Uri.encodeComponent(path)}'),
          headers: {'Authorization': 'Bearer $tok', 'Content-Type': 'image/jpeg'}, body: bytes);
      if (r.statusCode >= 200 && r.statusCode < 300) return path;
    } catch (_) {}
    await sb.storage.from(bucket).uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return path;
  }

  /// New listing: waits for review (ok 0, pd 1), like pub0() on the web for a free post.
  static Future<void> addProp(Map<String, dynamic> d) async {
    final id = DateTime.now().millisecondsSinceEpoch;
    final data = {...d, 'id': id, 'st': 'a', 'owner': myPhone, 'ok': 0, 'pd': 1};
    await sb.from('props').insert({'id': '$id', 'data': data});
  }

  static Future<void> updateProp(Prop p, Map<String, dynamic> patch) async {
    final data = {...p.raw, ...patch};
    if (_isOn(p.raw['rj'])) {
      data['rj'] = 0;
      data['pd'] = 1;
      data['rr'] = '';
    }
    await sb.from('props').update({'data': data}).eq('id', p.id);
  }

  static Future<void> deleteProp(Prop p) => sb.from('props').delete().eq('id', p.id);

  static bool _isOn(Object? v) => v == 1 || v == '1' || v == true;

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
        'bad_phone': 'رقم الهاتف غير صحيح (07XXXXXXXXX)',
        'short_pw': 'كلمة السر قصيرة (8 أحرف على الأقل)',
        'weak_pw': 'كلمة السر ضعيفة، خليها أصعب',
        'no_name': 'اكتب اسمك',
        'exists': 'هذا الرقم مسجّل من قبل. سجّل دخول',
        'bad_code': 'رمز التحقق غلط أو منتهي',
        'not_found': 'هذا الرقم مو مسجّل',
        'rate': 'طلبات كثيرة، انتظر شوية وجرّب',
      }[e] ??
      'صار خطأ ($e)';
}
