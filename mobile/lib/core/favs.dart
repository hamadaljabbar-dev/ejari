import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved listings, kept on the phone.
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

  void toggle(String id) {
    _ids.contains(id) ? _ids.remove(id) : _ids.add(id);
    _p?.setStringList('favs', _ids.toList());
    notifyListeners();
  }
}
