import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The site's four languages. Arabic is the source text; the others come from
/// the site's own dictionary (assets/i18n/tr.json: arabic -> [ku, tr, en]).
const kLangs = [('ar', 'العربية'), ('ku', 'کوردی'), ('tr', 'Türkçe'), ('en', 'English')];

class L {
  static final lang = ValueNotifier<String>('ar');
  static bool chosen = false;
  static Map<String, List<String>> _d = {};

  static Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    final v = p.getString('lang');
    chosen = v != null;
    lang.value = v ?? 'ar';
    try {
      final m = jsonDecode(await rootBundle.loadString('assets/i18n/tr.json')) as Map<String, dynamic>;
      _d = m.map((k, v) => MapEntry(k, (v as List).cast<String>()));
    } catch (_) {}
  }

  static Future<void> set(String v) async {
    chosen = true;
    lang.value = v;
    (await SharedPreferences.getInstance()).setString('lang', v);
  }

  static bool get rtl => lang.value == 'ar' || lang.value == 'ku';

  static String t(String ar) {
    final i = const {'ku': 0, 'tr': 1, 'en': 2}[lang.value];
    if (i == null) return ar;
    final e = _d[ar] ?? _d[ar.trim()];
    if (e != null && e[i].isNotEmpty) return e[i];
    return ar;
  }
}

extension Tr on String {
  String get tr => L.t(this);
}
