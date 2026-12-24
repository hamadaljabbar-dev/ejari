import 'package:flutter/material.dart';
import '../core/i18n.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/social.dart';
import '../core/theme.dart';
import '../core/applock.dart';
import '../core/fx.dart';
import 'package:google_fonts/google_fonts.dart';
import 'social_screens.dart';
import 'widgets.dart';
import 'lang.dart';
import 'web_page.dart';
import 'more_sections.dart' show ProviderJoinScreen, Places24Screen, LinesMineScreen;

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
  Widget build(BuildContext context) => const _SettingsBody();

  static Future<void> password(BuildContext c) => const SettingsScreen()._password(c);
  static Future<void> delete(BuildContext c) => const SettingsScreen()._delete(c);
}

class _SettingsBody extends StatefulWidget {
  const _SettingsBody();
  @override
  State<_SettingsBody> createState() => _SettingsBodyState();
}

class _SettingsBodyState extends State<_SettingsBody> {
  bool _snd = true, _hl = false, _bio = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) => setState(() {
          _snd = p.getBool('snd') ?? true;
          _hl = p.getString('ejari_hl') == '1';
          _bio = p.getBool('bio') ?? false;
        }));
  }

  void _push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  Widget _group(String t, List<Widget> rows) => Card(
        margin: const EdgeInsets.only(bottom: 14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Row(children: [
                Container(width: 4, height: 16, decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(4))),
                const SizedBox(width: 6),
                Text(t.tr, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              ]),
            ),
            ...rows,
          ]),
        ),
      );

  Widget _row(IconData i, Color c, String t, VoidCallback tap, {Widget? end, Color? tc}) => ListTile(
        leading: CircleAvatar(radius: 17, backgroundColor: c.withValues(alpha: .15), child: Icon(i, color: c, size: 19)),
        title: Text(t.tr, style: TextStyle(fontWeight: FontWeight.w600, color: tc)),
        trailing: end ?? const Icon(Icons.chevron_left),
        onTap: tap,
      );

  @override
  Widget build(BuildContext context) {
    final s = Social.instance, on = Api.signedIn;
    return Scaffold(
      appBar: AppBar(),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('الإعدادات'.tr, style: GoogleFonts.notoKufiArabic(fontSize: 24, fontWeight: FontWeight.w800, color: const Color(0xFF7A6200))),
        const SizedBox(height: 12),
        if (on)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(22)),
            child: Row(children: [
              Avatar('${s.me['photo'] ?? ''}', r: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, style: GoogleFonts.notoKufiArabic(color: kBlack, fontSize: 18, fontWeight: FontWeight.w800)),
                  if ('${s.me['un'] ?? ''}'.isNotEmpty) Text('@${s.me['un']}', style: const TextStyle(color: Colors.black54)),
                ]),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: kBlack, foregroundColor: kYellow, minimumSize: const Size(0, 40)),
                onPressed: () => _push(const EditProfileScreen()),
                child: Text('تعديل الملف الشخصي'.tr, style: const TextStyle(fontSize: 12)),
              ),
            ]),
          ),
        _group('المظهر والصوت', [
          _row(Icons.notifications_none, const Color(0xFF2266D6), 'أصوات التطبيق', () {}, end: Switch(value: _snd, onChanged: (v) async {
            setState(() => _snd = v);
            (await SharedPreferences.getInstance()).setBool('snd', v);
            Fx.setOn(v);
            if (v) Fx.ok();
          })),
          ValueListenableBuilder(
            valueListenable: themeMode,
            builder: (_, m, __) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(selectedBackgroundColor: kYellow, selectedForegroundColor: kBlack),
                  segments: [ButtonSegment(value: ThemeMode.light, label: Text('أبيض'.tr)), ButtonSegment(value: ThemeMode.dark, label: Text('داكن'.tr))],
                  selected: {m == ThemeMode.system ? (Theme.of(context).brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light) : m},
                  onSelectionChanged: (v) async {
                    themeMode.value = v.first;
                    (await SharedPreferences.getInstance()).setString('theme', v.first.name);
                  },
                ),
              ),
            ),
          ),
          _row(Icons.language, const Color(0xFF8A4FD3), 'اللغة', () => _push(const LangScreen(fromSettings: true)),
              end: Row(mainAxisSize: MainAxisSize.min, children: [Text(kLangs.firstWhere((x) => x.$1 == L.lang, orElse: () => kLangs.first).$2, style: TextStyle(color: Theme.of(context).hintColor)), const Icon(Icons.chevron_left)])),
          if (on)
            _row(Icons.history, const Color(0xFFF2662B), 'إخفاء آخر ظهوري', () {}, end: Switch(value: _hl, onChanged: (v) async {
              setState(() => _hl = v);
              (await SharedPreferences.getInstance()).setString('ejari_hl', v ? '1' : '0');
              sb.rpc('touch_seen', params: {'p_hide': v}).catchError((_) => null);
            })),
          _row(Icons.sports_esports_outlined, const Color(0xFFF2662B), 'استراحة (ألعاب)',
              () => _push(WebPage(path: '', title: 'استراحة (ألعاب)'.tr, js: 'try{openGame()}catch(_){}'))),
          _row(Icons.fingerprint, const Color(0xFF2266D6), 'الدخول السهل', () {}, end: Switch(value: _bio, onChanged: (v) async {
            final m = ScaffoldMessenger.of(context);
            if (v) {
              if (!await AppLock.can()) {
                m.showSnackBar(SnackBar(content: Text('جهازك ما يدعم البصمة أو قفل الشاشة غير مفعّل'.tr)));
                return;
              }
              if (!await AppLock.check()) return;
            }
            await AppLock.set(v);
            setState(() => _bio = v);
            m.showSnackBar(SnackBar(content: Text((v ? 'تفعّل الدخول السهل' : 'تم إيقاف الدخول السهل').tr)));
          })),
        ]),
        if (on)
          _group('الحساب', [
            _row(Icons.local_shipping_outlined, const Color(0xFF2266D6), 'سجّل كمزود توصيل', () => _push(const ProviderJoinScreen())),
            _row(Icons.place_outlined, const Color(0xFF22B07D), 'أماكني (24 ساعة)', () => _push(const Places24Screen())),
            _row(Icons.person_outline, const Color(0xFF8A4FD3), 'خطوطي', () => _push(const LinesMineScreen())),
            _row(Icons.call_outlined, const Color(0xFFF2662B), 'تغيير رقم الهاتف', () => _push(WebPage(path: '?a=chph', title: 'تغيير رقم الهاتف'.tr))),
            _row(Icons.lock_outline, const Color(0xFF7A6200), 'تغيير كلمة السر', () => SettingsScreen.password(context)),
            _row(Icons.privacy_tip_outlined, const Color(0xFF2266D6), 'سياسة الخصوصية',
                () => launchUrl(Uri.parse('https://ejari.site/privacy.html'), mode: LaunchMode.externalApplication)),
            _row(Icons.delete_outline, Colors.redAccent, 'حذف حسابي', () => SettingsScreen.delete(context), tc: Colors.redAccent),
          ])
        else
          _group('عام', [
            _row(Icons.privacy_tip_outlined, const Color(0xFF2266D6), 'سياسة الخصوصية',
                () => launchUrl(Uri.parse('https://ejari.site/privacy.html'), mode: LaunchMode.externalApplication)),
          ]),
        Center(child: Text('© جميع الحقوق محفوظة لشركة أجرلي'.tr, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12))),
      ]),
    );
  }
}
