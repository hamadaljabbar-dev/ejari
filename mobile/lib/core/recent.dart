import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Listings opened lately, newest first (kept on the phone).
class Recent extends ChangeNotifier {
  static final instance = Recent._();
  Recent._() {
    SharedPreferences.getInstance().then((p) {
      ids = p.getStringList('ejari_recent') ?? [];
      notifyListeners();
    });
  }
  List<String> ids = [];
  Future<void> add(String id) async {
    ids = [id, ...ids.where((x) => x != id)].take(12).toList();
    notifyListeners();
    (await SharedPreferences.getInstance()).setStringList('ejari_recent', ids);
  }
}
