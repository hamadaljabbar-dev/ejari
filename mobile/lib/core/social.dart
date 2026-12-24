import 'dart:math';

import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show RealtimeChannel, PostgresChangeEvent;
import 'fx.dart';
import 'package:flutter/foundation.dart';

import 'api.dart';

String _rid() {
  final r = Random.secure();
  String h(int n) => List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
  return '${h(8)}-${h(4)}-4${h(3)}-${(8 + r.nextInt(4)).toRadixString(16)}${h(3)}-${h(12)}';
}

int _ts(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

/// A chat line, from dms (between users about a listing) or msgs (customer service).
class Msg {
  final Map<String, dynamic> d;
  Msg(this.d);
  String get from => '${d['f'] ?? ''}';
  String get text => '${d['t'] ?? ''}';
  int get ts => _ts(d['ts']);
  String get key => '${d['k'] ?? ''}';
  String get a => '${d['a'] ?? ''}';
  String get b => '${d['b'] ?? ''}';
}

class Thread {
  final String key; // 'pid|renter' for a listing chat, 'support' for customer service
  final List<Msg> msgs;
  Thread(this.key, this.msgs);
  bool get support => key == 'support';
  String get propId => key.split('|').first;
  Msg get last => msgs.last;
  String other(String me) => support ? '' : (last.a == me ? last.b : last.a);
}

/// The signed-in user's profile, people, chats and notifications.
class Social extends ChangeNotifier {
  Social._();
  static final instance = Social._();

  Map<String, dynamic> me = {};
  final Map<String, Map<String, dynamic>> users = {}; // phone -> profile data
  List<Thread> threads = [];
  int _seen = -1;
  List<Map<String, dynamic>> notifs = [];

  String get phone => Api.myPhone;
  String get name => '${me['name'] ?? ''}';
  String get photo => '${me['photo'] ?? ''}';
  List<String> get following => [for (final x in (me['fl'] as List? ?? const [])) '$x'];
  List<String> get favs => [for (final x in (me['fv'] as List? ?? const [])) '$x'];

  Future<void> loadMe() async {
    if (!Api.signedIn) return;
    final r = await sb.from('profiles').select('data').eq('id', Api.myId).maybeSingle();
    me = Map<String, dynamic>.from((r?['data'] as Map?) ?? {});
    notifyListeners();
  }

  Future<void> saveMe(Map<String, dynamic> patch) async {
    final data = {...me, ...patch};
    await sb.from('profiles').update({'data': data}).eq('id', Api.myId);
    me = data;
    notifyListeners();
  }

  Future<void> loadUsers() async {
    final rows = await sb.from('profiles').select('phone,data');
    for (final r in rows) {
      if (r['data'] is Map) users['${r['phone']}'] = Map<String, dynamic>.from(r['data']);
    }
    notifyListeners();
  }

  String nameOf(String ph) {
    final n = '${users[ph]?['name'] ?? ''}';
    return n.isEmpty ? 'مستخدم' : n;
  }

  String photoOf(String ph) => '${users[ph]?['photo'] ?? ''}';
  int followersOf(String ph) => users.values.where((u) => (u['fl'] as List? ?? const []).contains(ph)).length;

  Future<void> toggleFollow(String ph) async {
    final l = following;
    final on = l.contains(ph);
    on ? l.remove(ph) : l.add(ph);
    await saveMe({'fl': l});
    if (!on) await _notify({'k': 'f', 'to': ph});
  }

  Future<void> setFavs(List<String> ids) => saveMe({'fv': ids});

  Future<void> loadChats() async {
    if (!Api.signedIn) return;
    final me = phone;
    final dms = await sb.from('dms').select('data').order('created_at').limit(3000);
    final sup = await sb.from('msgs').select('data').eq('data->>th', me).order('created_at').limit(1000);
    final by = <String, List<Msg>>{};
    for (final r in dms) {
      final m = Msg(Map<String, dynamic>.from(r['data'] as Map));
      if (m.key.isEmpty || (m.a != me && m.b != me)) continue;
      (by[m.key] ??= []).add(m);
    }
    final list = [for (final e in by.entries) Thread(e.key, e.value..sort((x, y) => x.ts.compareTo(y.ts)))];
    final s = [for (final r in sup) Msg(Map<String, dynamic>.from(r['data'] as Map))]..sort((x, y) => x.ts.compareTo(y.ts));
    list.sort((x, y) => y.last.ts.compareTo(x.last.ts));
    // a new message from someone else since the last load: ding, as the site does
    int inc(List<Thread> l) => l.fold(0, (n, t) => n + t.msgs.where((m) => m.from != me && m.from != 'u').length);
    final before = _seen, now = inc(list) + s.where((m) => m.from != 'u').length;
    _seen = now;
    if (before >= 0 && now > before) Fx.msg();
    threads = [Thread('support', s), ...list];
    notifyListeners();
  }

  Thread thread(String key) => threads.firstWhere((t) => t.key == key, orElse: () => Thread(key, []));

  /// Sends a message in a listing chat. [owner] is the listing's owner, [renter] the other side.
  Future<void> sendDm(String propId, String owner, String renter, String text) async {
    final me = phone, now = DateTime.now().millisecondsSinceEpoch, key = '$propId|$renter';
    final d = {'f': me, 'ts': now, 'k': key, 'a': owner, 'b': renter, 't': text};
    await sb.from('dms').insert({'id': _rid(), 'data': d});
    Fx.send();
    await _notify({'k': 'm', 'to': me == owner ? renter : owner, 'pid': propId});
    _append(key, d);
  }

  Future<void> sendSupport(String text) async {
    final d = {'f': 'u', 't': text, 'ts': DateTime.now().millisecondsSinceEpoch, 'th': phone};
    await sb.from('msgs').insert({'id': _rid(), 'data': d});
    Fx.send();
    _append('support', d);
  }

  void _append(String key, Map<String, dynamic> d) {
    final i = threads.indexWhere((t) => t.key == key);
    if (i < 0) {
      threads.add(Thread(key, [Msg(d)]));
    } else {
      threads[i].msgs.add(Msg(d));
    }
    notifyListeners();
  }

  Future<void> _notify(Map<String, dynamic> n) async {
    try {
      await sb.from('notifs').insert({'id': _rid(), 'data': {...n, 'from': phone, 'ts': DateTime.now().millisecondsSinceEpoch}});
    } catch (_) {}
  }

  Future<void> loadNotifs() async {
    if (!Api.signedIn) return;
    final rows = await sb.from('notifs').select('id,data').eq('data->>to', phone).order('created_at', ascending: false).limit(60);
    notifs = [for (final r in rows) {...Map<String, dynamic>.from(r['data'] as Map), '_id': r['id']}];
    notifyListeners();
  }

  // ---------- live messages and unread counts
  RealtimeChannel? _live;
  Map<String, int> _read = {};
  String? openThread; // the chat on screen, read as messages arrive

  Future<void> _loadRead() async {
    final p = await SharedPreferences.getInstance();
    try {
      _read = {for (final e in (jsonDecode(p.getString('ejari_read') ?? '{}') as Map).entries) '${e.key}': (e.value as num).toInt()};
    } catch (_) {}
  }

  // reads (the site's ✓✓): key -> reader -> ts
  final Map<String, Map<String, int>> _rd = {};
  final Map<String, int> _typing = {};
  void Function(String key, String from, String text)? onIncoming;

  int readBy(String key, String who) => _rd[key]?[who] ?? 0;
  bool typing(String key) => (_typing[key] ?? 0) > DateTime.now().millisecondsSinceEpoch;

  Future<void> loadReads() async {
    try {
      final r = await sb.from('reads').select('data');
      for (final x in r) {
        final d = x['data'];
        if (d is Map) (_rd['${d['k']}'] ??= {})['${d['by']}'] = (num.tryParse('${d['ts']}') ?? 0).toInt();
      }
      final me = phone;
      _rd.forEach((k, v) {
        final t = v[me] ?? 0;
        if (t > (_read[k] ?? 0)) _read[k] = t;
      });
      notifyListeners();
    } catch (_) {}
  }

  // «يكتب الآن…»: a broadcast channel per chat, joined while it is open (nothing is stored)
  int _lastTyping = 0;
  RealtimeChannel? _ty;
  String? _tyKey;
  static String _h(String k) {
    var h = 0x811c9dc5;
    for (final c in k.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(36);
  }

  void openTyping(String key) {
    if (!Api.signedIn || key == 'support' || _tyKey == key) return;
    closeTyping();
    _tyKey = key;
    _ty = sb.channel('ty-${_h(key)}')
      ..onBroadcast(event: 'typing', callback: (p) {
        if ('${p['by'] ?? ''}' == phone || '${p['k']}' != key) return;
        _typing[key] = DateTime.now().millisecondsSinceEpoch + 4000;
        notifyListeners();
        Future.delayed(const Duration(milliseconds: 4100), notifyListeners);
      })
      ..subscribe();
  }

  void closeTyping() {
    if (_ty != null) sb.removeChannel(_ty!);
    _ty = null;
    _tyKey = null;
  }

  void sendTyping(String key) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastTyping < 2500 || _ty == null || _tyKey != key) return;
    _lastTyping = now;
    _ty!.sendBroadcastMessage(event: 'typing', payload: {'k': key, 'by': phone});
  }

  int unreadIn(Thread t) {
    final r = _read[t.key] ?? 0, me = phone;
    return t.msgs.where((m) => m.ts > r && m.from != me && !(t.support && m.from == 'u')).length;
  }

  int get unread => threads.fold(0, (n, t) => n + unreadIn(t));

  Future<void> markRead(String key) async {
    final t = threads.where((x) => x.key == key).firstOrNull;
    if (t == null || t.msgs.isEmpty) return;
    final was = _read[key] ?? 0;
    _read[key] = t.last.ts;
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('ejari_read', jsonEncode(_read));
    // tell the other side, as the site does (reads table)
    final me = phone, other = t.support ? '' : t.other(me);
    final lastIn = t.msgs.where((m) => m.from != me).fold(0, (a, m) => m.ts > a ? m.ts : a);
    if (t.support || other.isEmpty || lastIn == 0 || readBy(key, me) >= lastIn || (was >= t.last.ts && readBy(key, me) > 0)) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    (_rd[key] ??= {})[me] = now;
    try {
      await sb.from('reads').upsert({'id': '$key|$me', 'data': {'k': key, 'by': me, 'to': other, 'ts': now}});
    } catch (_) {}
  }

  /// Starts once signed in: loads the chats and listens for new messages, so they arrive at once.
  Future<void> startLive() async {
    if (!Api.signedIn || _live != null) return;
    await _loadRead();
    final first = _read.isEmpty;
    await loadReads();
    try {
      await loadChats();
    } catch (_) {}
    if (first) {
      // first run: what is already there counts as read, only new messages get a badge
      for (final t in threads) {
        if (t.msgs.isNotEmpty) _read[t.key] = t.last.ts;
      }
      _read['_'] = 1;
      (await SharedPreferences.getInstance()).setString('ejari_read', jsonEncode(_read));
      notifyListeners();
    }
    void onRow(String table, Map<String, dynamic> row) {
      final d = row['data'];
      if (d is! Map) return;
      final m = Map<String, dynamic>.from(d), me = phone;
      if (table == 'dms') {
        final k = '${m['k'] ?? ''}';
        if (k.isEmpty || (m['a'] != me && m['b'] != me) || m['f'] == me) return;
        _append(k, m);
      } else {
        if (m['th'] != me || m['f'] == 'u') return;
        _append('support', m);
      }
      _seen++;
      Fx.msg();
      final k = table == 'dms' ? '${m['k']}' : 'support';
      _typing.remove(k);
      if (openThread == k) {
        markRead(k);
      } else {
        onIncoming?.call(k, table == 'dms' ? '${m['f']}' : 'support', '${m['t'] ?? ''}');
      }
    }

    _live = sb.channel('live-$phone')
      ..onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'dms', callback: (x) => onRow('dms', x.newRecord))
      ..onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'msgs', callback: (x) => onRow('msgs', x.newRecord))
      ..onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'reads', callback: (x) {
        final d = x.newRecord['data'];
        if (d is Map) {
          (_rd['${d['k']}'] ??= {})['${d['by']}'] = (num.tryParse('${d['ts']}') ?? 0).toInt();
          notifyListeners();
        }
      })

      ..subscribe();
  }

  void stopLive() {
    if (_live != null) sb.removeChannel(_live!);
    _live = null;
  }

  Future<void> deleteNotif(Map<String, dynamic> n) async {
    notifs.remove(n);
    notifyListeners();
    try {
      await sb.from('notifs').delete().eq('id', '${n['_id']}');
    } catch (_) {}
  }

  void clear() {
    stopLive();
    me = {};
    threads = [];
    notifs = [];
    notifyListeners();
  }
}

const kNotifText = {
  'm': 'أرسل لك رسالة',
  's': 'رد عليك فريق خدمة العملاء',
  'f': 'بدأ يتابعك',
  'a': 'تمت الموافقة على إعلانك',
  'x': 'تم رفض إعلانك',
  'v': 'شاهد عقارك',
  'l': 'أعجب بعقارك',
  'n': 'نشر عقاراً جديداً',
  'ss': 'إعلان جديد يطابق بحثك',
  'dr': 'نزل سعر عقار بمفضلتك',
  'pn': 'تم تثبيت إعلانك بالواجهة',
  'ap': 'قدّم طلباً على عقارك',
  'as': 'ردّ المؤجر على طلبك',
};
