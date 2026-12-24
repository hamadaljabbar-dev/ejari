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
