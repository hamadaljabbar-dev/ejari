import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'social.dart';

/// Saved listings: kept on the phone, and in the account (profile fv) when signed in,
/// so they match the web app.
class Favs extends ChangeNotifier {
  Favs._();
  static final instance = Favs._();
  final Set<String> _ids = {};
  SharedPreferences? _p;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    _ids.addAll(_p!.getStringList('favs') ?? const []);
  }

  bool has(String id) => _ids.contains(id);

  // price when it was saved, to spot a drop ("نزل السعر")
  Map<String, num> get _fp {
    final m = <String, num>{};
    for (final x in _p?.getStringList('ejari_fp') ?? const <String>[]) {
      final i = x.indexOf('=');
      if (i > 0) m[x.substring(0, i)] = num.tryParse(x.substring(i + 1)) ?? 0;
    }
    return m;
  }

  /// Notes the price of a saved listing the first time it is seen; returns how much it dropped since (0 if not).
  num dropOf(String id, num price) {
    if (!has(id) || price <= 0 || _p == null) return 0;
    final m = _fp, was = m[id];
    if (was == null) {
      m[id] = price;
      _p!.setStringList('ejari_fp', [for (final e in m.entries) '${e.key}=${e.value}']);
      return 0;
    }
    return was > price ? was - price : 0;
  }
  Set<String> get ids => _ids;

  /// After sign-in: join the phone's list with the account's and save both.
  Future<void> mergeAccount() async {
    final acc = Social.instance.favs.toSet();
    final all = {..._ids, ...acc};
    _ids
      ..clear()
      ..addAll(all);
    _p?.setStringList('favs', _ids.toList());
    notifyListeners();
    if (all.length != acc.length) await _sync();
  }

  void toggle(String id) {
    _ids.contains(id) ? _ids.remove(id) : _ids.add(id);
    _p?.setStringList('favs', _ids.toList());
    notifyListeners();
    _sync();
  }

  Future<void> _sync() async {
    if (!Api.signedIn || Social.instance.me.isEmpty) return;
    try {
      await Social.instance.saveMe({'fv': [for (final i in _ids) int.tryParse(i) ?? i]});
    } catch (_) {}
  }
}
