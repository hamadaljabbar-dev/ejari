import 'package:flutter/material.dart';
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
        title: const Text('تغيير كلمة السر'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: old, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة السر الحالية')),
          const SizedBox(height: 10),
          TextField(controller: pw, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة السر الجديدة')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تغيير'))],
      ),
    );
    if (ok != true || !context.mounted) return;
    final r = await Api.fn('change-pw', {'old': old.text, 'pw': pw.text});
    if (!context.mounted) return;
    final e = r['error']?.toString();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e == null
            ? 'تم تغيير كلمة السر'
            : const {'bad_old': 'كلمة السر الحالية غلط', 'short_pw': 'كلمة السر قصيرة', 'weak_pw': 'كلمة السر ضعيفة، خليها أصعب'}[e] ?? Api.errMsg(e))));
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: const Text('سيتم حذف حسابك وإعلاناتك ورسائلك نهائياً ولا يمكن التراجع. متأكد؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white), onPressed: () => Navigator.pop(c, true), child: const Text('احذف حسابي')),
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
        appBar: AppBar(title: const Text('الإعدادات')),
        body: ListView(children: [
          const Padding(padding: EdgeInsets.fromLTRB(16, 16, 16, 6), child: Text('المظهر', style: TextStyle(fontWeight: FontWeight.w700))),
          ValueListenableBuilder(
            valueListenable: themeMode,
            builder: (_, m, __) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(value: ThemeMode.system, label: Text('حسب الجهاز')),
                  ButtonSegment(value: ThemeMode.light, label: Text('فاتح')),
                  ButtonSegment(value: ThemeMode.dark, label: Text('داكن')),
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
            ListTile(leading: const Icon(Icons.lock_outline), title: const Text('تغيير كلمة السر'), onTap: () => _password(context)),
            ListTile(
              leading: const Icon(Icons.delete_forever_outlined, color: Colors.redAccent),
              title: const Text('حذف الحساب', style: TextStyle(color: Colors.redAccent)),
              onTap: () => _delete(context),
            ),
            const Divider(),
          ],
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('سياسة الخصوصية'),
            onTap: () => launchUrl(Uri.parse('https://ejari.site/privacy.html'), mode: LaunchMode.externalApplication),
          ),
          const ListTile(leading: Icon(Icons.info_outline), title: Text('أجرلي'), subtitle: Text('الإصدار 1.1.0')),
        ]),
      );
}
