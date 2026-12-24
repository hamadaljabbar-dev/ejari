import 'package:flutter/material.dart';
import '../core/i18n.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/social.dart';

/// Light, dark or follow the phone; saved on the phone.
final themeMode = ValueNotifier(ThemeMode.system);

Future<void> loadThemeMode() async {
  final v = (await SharedPreferences.getInstance()).getString('theme');
  themeMode.value = ThemeMode.values.firstWhere((m) => m.name == v, orElse: () => ThemeMode.system);
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _password(BuildContext context) async {
    final old = TextEditingController(), pw = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('تغيير كلمة السر'.tr),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: old, obscureText: true, decoration: InputDecoration(labelText: 'كلمة السر الحالية'.tr)),
          const SizedBox(height: 10),
          TextField(controller: pw, obscureText: true, decoration: InputDecoration(labelText: 'كلمة السر الجديدة'.tr)),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text('إلغاء'.tr)), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('تغيير'.tr))],
      ),
    );
    if (ok != true || !context.mounted) return;
    final r = await Api.fn('change-pw', {'old': old.text, 'pw': pw.text});
    if (!context.mounted) return;
    final e = r['error']?.toString();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e == null
            ? 'تم تغيير كلمة السر'
            : {'bad_old': 'كلمة السر الحالية غلط', 'short_pw': 'كلمة السر قصيرة', 'weak_pw': 'كلمة السر ضعيفة، خليها أصعب'}[e] ?? Api.errMsg(e))));
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text('سيتم حذف حسابك وإعلاناتك ورسائلك نهائياً ولا يمكن التراجع. متأكد؟'.tr),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text('لا'.tr)),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white), onPressed: () => Navigator.pop(c, true), child: Text('احذف حسابي'.tr)),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final r = await Api.fn('delete-me');
    if (!context.mounted) return;
    if (r['error'] != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(Api.errMsg('${r['error']}'))));
      return;
    }
    await Api.logout();
    Social.instance.clear();
    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('الإعدادات'.tr)),
        body: ListView(children: [
          Padding(padding: EdgeInsets.fromLTRB(16, 16, 16, 6), child: Text('المظهر'.tr, style: TextStyle(fontWeight: FontWeight.w700))),
          ValueListenableBuilder(
            valueListenable: themeMode,
            builder: (_, m, __) => Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<ThemeMode>(
                segments: [
                  ButtonSegment(value: ThemeMode.system, label: Text('حسب الجهاز'.tr)),
                  ButtonSegment(value: ThemeMode.light, label: Text('فاتح'.tr)),
                  ButtonSegment(value: ThemeMode.dark, label: Text('داكن'.tr)),
                ],
                selected: {m},
                onSelectionChanged: (v) async {
                  themeMode.value = v.first;
                  (await SharedPreferences.getInstance()).setString('theme', v.first.name);
                },
              ),
            ),
          ),
          const Divider(height: 32),
          if (Api.signedIn) ...[
            ListTile(leading: const Icon(Icons.lock_outline), title: Text('تغيير كلمة السر'.tr), onTap: () => _password(context)),
            ListTile(
              leading: const Icon(Icons.delete_forever_outlined, color: Colors.redAccent),
              title: Text('حذف الحساب'.tr, style: TextStyle(color: Colors.redAccent)),
              onTap: () => _delete(context),
            ),
            const Divider(),
          ],
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text('سياسة الخصوصية'.tr),
            onTap: () => launchUrl(Uri.parse('https://ejari.site/privacy.html'), mode: LaunchMode.externalApplication),
          ),
          ListTile(leading: Icon(Icons.info_outline), title: Text('أجرلي'.tr), subtitle: Text('الإصدار 1.1.0'.tr)),
        ]),
      );
}
