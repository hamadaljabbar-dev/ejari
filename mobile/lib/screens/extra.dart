import 'dart:math';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/social.dart';
import '../core/theme.dart';
import 'more_sections.dart' show openUrl, waLink;
import 'social_screens.dart';

const kCsPhone = '07723419060';

Widget _title(BuildContext c, String t, [String sub = '']) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t.tr, style: GoogleFonts.notoKufiArabic(fontSize: 24, fontWeight: FontWeight.w800, color: const Color(0xFF7A6200))),
        if (sub.isNotEmpty) Text(sub.tr, style: TextStyle(color: Theme.of(c).hintColor)),
      ]),
    );

/// «اتصل بنا»
class ContactScreen extends StatelessWidget {
  const ContactScreen({super.key});
  @override
  Widget build(BuildContext context) {
    Widget row(IconData i, Color c, String t, String sub, VoidCallback tap) => ListTile(
          leading: CircleAvatar(backgroundColor: c.withValues(alpha: .15), child: Icon(i, color: c)),
          title: Text(t.tr, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: sub.isEmpty ? null : Text(sub, textDirection: TextDirection.ltr, textAlign: TextAlign.end),
          trailing: const Icon(Icons.chevron_left),
          onTap: tap,
        );
    return Scaffold(
      appBar: AppBar(),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _title(context, 'اتصل بنا'),
        Card(
          child: Column(children: [
            row(Icons.call_outlined, const Color(0xFFF2662B), 'اتصال', kCsPhone, () => openUrl('tel:$kCsPhone')),
            row(Icons.chat_outlined, const Color(0xFF2266D6), 'واتساب', kCsPhone, () => openUrl(waLink(kCsPhone))),
            row(Icons.mail_outline, const Color(0xFF22B07D), 'البريد الإلكتروني', 'support@ejari.site', () => openUrl('mailto:support@ejari.site')),
            row(Icons.support_agent, const Color(0xFF8A4FD3), 'مراسلة خدمة العملاء', '', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChatScreen(threadKey: 'support')))),
          ]),
        ),
      ]),
    );
  }
}

/// «اقتراحات وشكاوي»: sent with the site's fb_send, no sign-in needed.
class SuggestScreen extends StatefulWidget {
  const SuggestScreen({super.key});
  @override
  State<SuggestScreen> createState() => _SuggestScreenState();
}

class _SuggestScreenState extends State<SuggestScreen> {
  static const _k = {'s': ('اقتراح', '💡'), 'c': ('شكوى', '⚠️'), 'b': ('مشكلة تقنية', '🛠️'), 't': ('ملاحظة عن فني', '👷')};
  String _kind = 's';
  bool _busy = false;
  final _t = TextEditingController(), _h = TextEditingController();

  Future<String> _tk() async {
    final p = await SharedPreferences.getInstance();
    var t = p.getString('ejari_fbt') ?? '';
    if (!RegExp(r'^[A-Za-z0-9_-]{16,64}$').hasMatch(t)) {
      final r = Random.secure();
      t = List.generate(24, (_) => r.nextInt(36).toRadixString(36)).join();
      await p.setString('ejari_fbt', t);
    }
    return t;
  }

  Future<void> _send() async {
    final t = _t.text.trim();
    final m = ScaffoldMessenger.of(context);
    if (t.length < 5) {
      m.showSnackBar(SnackBar(content: Text('اكتب رسالتك (5 أحرف على الأقل)'.tr)));
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await sb.rpc('fb_send', params: {'p_k': _kind, 'p_t': t, 'p_tk': await _tk(), 'p_tech': _kind == 't' ? _h.text.trim() : ''});
      if (r is Map && r['ok'] case true || 1) {
        _t.clear();
        _h.clear();
        m.showSnackBar(SnackBar(content: Text('وصلتنا رسالتك، شكراً لك 🙏'.tr)));
      } else {
        m.showSnackBar(SnackBar(content: Text((r is Map && r['err'] == 'rate' ? 'وصلت الحد اليومي (3 رسائل)' : 'تعذر الإرسال').tr)));
      }
    } catch (_) {
      m.showSnackBar(SnackBar(content: Text('تعذر الإرسال، تأكد من الإنترنت'.tr)));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          _title(context, 'اقتراحات وشكاوي', 'رأيك يطوّر أجرلي. تكدر ترسل بدون تسجيل دخول، وردّنا يطلع لك هنا.'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  height: 44,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final e in _k.entries)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          showCheckmark: false,
                          selectedColor: kYellow,
                          label: Text('${e.value.$1.tr} ${e.value.$2}'),
                          selected: _kind == e.key,
                          onSelected: (_) => setState(() => _kind = e.key),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                if (_kind == 't') ...[
                  TextField(controller: _h, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: 'رقم الفني أو اسمه'.tr)),
                  const SizedBox(height: 10),
                ],
                Text('رسالتك'.tr),
                const SizedBox(height: 6),
                TextField(controller: _t, minLines: 5, maxLines: 8, maxLength: 1000, decoration: InputDecoration(hintText: 'اكتب هنا...'.tr)),
                SizedBox(height: 52, child: FilledButton(onPressed: _busy ? null : _send, child: Text((_busy ? 'جاري الإرسال…' : 'إرسال').tr, style: const TextStyle(fontSize: 17)))),
              ]),
            ),
          ),
        ]),
      );
}

/// «ادعُ صديقاً»: the user's invite code (EJ + uid), as on the site.
class InviteScreen extends StatelessWidget {
  const InviteScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Social.instance, code = 'EJ${s.me['uid'] ?? ''}';
    final n = s.users.values.where((u) => u['inv'] == s.phone).length;
    return Scaffold(
      appBar: AppBar(),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _title(context, 'ادعُ صديقاً واحصل على مكافأة'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('شارك كود الدعوة مع أصدقائك حتى ينضمون لأجرلي.'.tr),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(14)),
                child: SelectableText(code, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 4)),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: () => SharePlus.instance.share(ShareParams(text: '${'سجّل بأجرلي واكتب كود الدعوة'.tr} $code ${'عند التسجيل'.tr}\nhttps://ejari.site')),
                  child: Text('مشاركة الدعوة'.tr, style: const TextStyle(fontSize: 17)),
                ),
              ),
              const SizedBox(height: 10),
              Text('${'دعوات ناجحة'.tr}: $n', style: TextStyle(color: Theme.of(context).hintColor)),
            ]),
          ),
        ),
      ]),
    );
  }
}
