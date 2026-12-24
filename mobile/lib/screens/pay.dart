import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import '../core/api.dart';
import '../core/fx.dart';
import '../core/i18n.dart';
import 'home.dart';
import '../core/models.dart';
import '../core/theme.dart';
import 'more_sections.dart' show openUrl, waLink;
import 'post.dart';
import 'widgets.dart';

// ---------- shared: settings, wallet, payments (the site's swiftpay edge function)

Map<String, dynamic> _cfg = {};
List<String> _adv = [];
Future<void> _loadCfg() async {
  try {
    final r = await sb.from('settings').select('data').eq('id', 'main').maybeSingle();
    final d = Map<String, dynamic>.from((r?['data'] as Map?) ?? {});
    _cfg = Map<String, dynamic>.from((d['cfg'] as Map?) ?? {});
    _adv = [for (final x in (d['adv'] as List? ?? const [])) '$x'];
  } catch (_) {}
}

num _n(String k, num def) => num.tryParse('${_cfg[k] ?? ''}') ?? def;
num get pinPrice => _n('pinPrice', 25000) == 0 ? 25000 : _n('pinPrice', 25000);
num get pinDays => _n('pinDays', 7);
num boostPrice(int d) => _n('boost$d', const {5: 5000, 10: 10000, 30: 25000}[d]!);
List<int> get walletPacks {
  final l = _cfg['walletPacks'];
  final v = l is List ? [for (final x in l) (num.tryParse('$x') ?? 0).toInt()].where((x) => x > 0).toList() : <int>[];
  return v.isEmpty ? [10000, 25000, 50000] : v;
}

Future<Map<String, dynamic>> spFn(String action, [Map<String, dynamic>? body]) async {
  final tok = sb.auth.currentSession?.accessToken ?? kSbKey;
  try {
    final r = await http.post(Uri.parse('$kSbUrl/functions/v1/swiftpay'),
        headers: {'Content-Type': 'application/json', 'apikey': kSbKey, 'Authorization': 'Bearer $tok'}, body: jsonEncode({'action': action, ...?body}));
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    final m = j is Map<String, dynamic> ? j : <String, dynamic>{};
    if (r.statusCode >= 400 && m['error'] == null) m['error'] = 'http${r.statusCode}';
    return m;
  } catch (_) {
    return {'error': 'net'};
  }
}

class Wallet {
  static num bal = 0;
  static List<Map<String, dynamic>> tx = [];
  static Future<void> load() async {
    try {
      final r = await sb.rpc('wallet_get');
      if (r is Map && r['ok'] case true || 1) {
        bal = num.tryParse('${r['bal']}') ?? 0;
        tx = [for (final x in (r['tx'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
      }
    } catch (_) {}
  }
}

Future<String?> _vcode() async {
  final p = await SharedPreferences.getInstance();
  try {
    final v = jsonDecode(p.getString('ejari_vc') ?? 'null');
    if (v is Map && v['c'] != null && (num.tryParse('${v['exp']}') ?? 0) > DateTime.now().millisecondsSinceEpoch) return '${v['c']}';
  } catch (_) {}
  return null;
}

const _done = {
  'promo': 'إعلانك صار مروّج ومميز',
  'renew': 'تم تجديد إعلانك 10 أيام',
  'pin': 'إعلانك صار مثبّت بأعلى الواجهة',
  'topup': 'انضاف المبلغ لرصيدك',
};

String _err(Object? e) => switch ('$e') {
      'wallet_max' => 'رصيدك سيتجاوز الحد الأعلى المسموح، اشحن مبلغ أقل',
      'wallet_daycap' => 'وصلت حد الشحن اليومي، حاول بكرة',
      'already_boosted' => 'إعلانك مروّج حالياً، تكدر تروّج مرة ثانية بعد الانتهاء',
      'not_live' => 'التثبيت متاح بس للإعلانات المنشورة',
      'rate' => 'محاولات دفع كثيرة، حاول بعد ساعة',
      'not_configured' => 'الدفع الإلكتروني غير متوفر حالياً، تواصل ويا خدمة العملاء',
      'already_paid' => 'الإعلان مدفوع ✓',
      _ => 'تعذر فتح بوابة الدفع، حاول لاحقاً',
    };

/// Pays as the site's spPay does: asks wallet or gateway (unless a top-up), then calls swiftpay.
Future<bool> pay(BuildContext context, {String pid = '', required String kind, Map<String, dynamic> xt = const {}}) async {
  final m = ScaffoldMessenger.of(context);
  void say(String t) => m.showSnackBar(SnackBar(content: Text(t.tr)));
  var w = 0;
  if (kind != 'topup' && '${_cfg['walletOff'] ?? ''}' != '1') {
    await Wallet.load();
    if (!context.mounted) return false;
    final v = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('طريقة الدفع'.tr, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text('${'رصيدك الحالي'.tr} ${money(Wallet.bal)}'),
            const SizedBox(height: 12),
            if (Wallet.bal > 0)
              ListTile(leading: const Text('💰', style: TextStyle(fontSize: 24)), title: Text('ادفع من رصيدي'.tr), onTap: () => Navigator.pop(c, 1))
            else
              ListTile(leading: const Text('💰', style: TextStyle(fontSize: 24)), title: Text('اشحن رصيدك'.tr), subtitle: Text('رصيدك صفر حالياً'.tr), onTap: () => Navigator.pop(c, 2)),
            ListTile(leading: const Text('💳', style: TextStyle(fontSize: 24)), title: Text('ادفع بالبوابة'.tr), onTap: () => Navigator.pop(c, 0)),
          ]),
        ),
      ),
    );
    if (v == null) return false;
    if (v == 2) {
      if (context.mounted) Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen()));
      return false;
    }
    w = v;
  }
  final vc = kind == 'topup' ? '' : (await _vcode() ?? '');
  var r = await spFn('init', {'pid': pid, 'promo': '', 'kind': kind, 'vcode': vc, ...xt, 'wallet': w});
  if (r['error'] == 'bad_code') {
    (await SharedPreferences.getInstance()).remove('ejari_vc');
    say('كود التخفيض انتهى أو استُخدم. أعد المحاولة من دون خصم');
    return false;
  }
  if (r['error'] == 'funds') {
    say('رصيدك ما يكفي، كمّل الدفع بالبوابة');
    r = await spFn('init', {'pid': pid, 'promo': '', 'kind': kind, 'vcode': vc, ...xt, 'wallet': 0});
  }
  if (r['wallet'] != null && r['wallet'] != false && r['wallet'] != 0) {
    Wallet.bal = num.tryParse('${r['bal']}') ?? Wallet.bal;
    await Listings.instance.load();
    if (context.mounted) celebrate(context);
    say('${'تم الدفع من رصيدك ✓'.tr} ${(_done[kind] ?? '').tr}');
    return true;
  }
  if (r['free'] == true) {
    say('تم التجديد ✓');
    await Listings.instance.load();
    return true;
  }
  if (r['url'] != null) {
    (await SharedPreferences.getInstance()).setString('ejari_sp', jsonEncode({'ref': r['ref'], 'kind': kind, 'ts': DateTime.now().millisecondsSinceEpoch}));
    say('جاري فتح بوابة الدفع…');
    await launchUrl(Uri.parse('${r['url']}'), mode: LaunchMode.externalApplication);
    return false;
  }
  say(_err(r['error']));
  return false;
}

/// After coming back from the gateway: tells the user once it is paid.
Future<void> payCheck(BuildContext context) async {
  final p = await SharedPreferences.getInstance();
  Map? o;
  try {
    o = jsonDecode(p.getString('ejari_sp') ?? 'null') as Map?;
  } catch (_) {}
  if (o == null || !Api.signedIn) return;
  final r = await spFn('status', {'ref': o['ref']});
  if (r['paid'] == true) {
    await p.remove('ejari_sp');
    await Listings.instance.load();
    await Wallet.load();
    if (context.mounted) {
      celebrate(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${'تم استلام الدفع ✓'.tr} ${(_done['${r['kind'] ?? o['kind']}'] ?? '').tr}')));
    }
  } else if (r['error'] == 'not_found' || DateTime.now().millisecondsSinceEpoch - ((o['ts'] as num?) ?? 0) > 3 * 3600000) {
    await p.remove('ejari_sp');
  }
}

mixin _PayResume<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {
  void onPaid();
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) payCheck(context).then((_) => mounted ? onPaid() : null);
  }
}

Widget _h(BuildContext c, String t, [String sub = '']) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t.tr, style: GoogleFonts.notoKufiArabic(fontSize: 24, fontWeight: FontWeight.w800, color: const Color(0xFF7A6200))),
        if (sub.isNotEmpty) Text(sub.tr, style: TextStyle(color: Theme.of(c).hintColor)),
      ]),
    );

// ---------- «محفظتي»

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> with WidgetsBindingObserver, _PayResume {
  final _code = TextEditingController();
  bool _busy = false;
  static const _wk = {'topup': 'شحن رصيد', 'spend': 'دفع من الرصيد', 'refund': 'استرجاع', 'grant': 'هدية من أجرلي', 'adjust': 'تعديل من الإدارة'};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    payCheck(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void onPaid() => _load();

  Future<void> _load() async {
    await Future.wait([Wallet.load(), _loadCfg()]);
    if (mounted) setState(() {});
  }

  Future<void> _redeem() async {
    final c = _code.text.trim(), m = ScaffoldMessenger.of(context);
    if (c.isEmpty) return m.showSnackBar(SnackBar(content: Text('اكتب كود الشحن'.tr))) as dynamic;
    setState(() => _busy = true);
    Map r = {};
    try {
      final x = await sb.rpc('wallet_redeem', params: {'p_code': c});
      if (x is Map) r = x;
    } catch (_) {}
    setState(() => _busy = false);
    if (r['ok'] case true || 1) {
      _code.clear();
      m.showSnackBar(SnackBar(content: Text('${'تم الشحن ✓'.tr} ${money(num.tryParse('${r['amt']}') ?? 0)}')));
      _load();
    } else {
      m.showSnackBar(SnackBar(
          content: Text((r['err'] == 'rate' ? 'محاولات خاطئة كثيرة، جرّب بعد ساعة' : r['err'] == 'bad_code' ? 'الكود غير صحيح أو مستخدم أو منتهي' : 'تعذر الشحن، حاول لاحقاً').tr)));
    }
  }

  Future<void> _top(int n) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text('${'تشحن رصيدك بمبلغ'.tr} ${money(n)}؟ ${'الدفع إلكتروني وينضاف الرصيد فوراً بعد الدفع.'.tr}'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text('لا'.tr)), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('نعم'.tr))],
      ),
    );
    if (ok == true && mounted) await pay(context, kind: 'topup', xt: {'pack': n, 'w': 0});
  }

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).hintColor;
    return Scaffold(
      appBar: AppBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          _h(context, 'رصيدي'),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(22)),
            child: Column(children: [
              Text('رصيدك الحالي'.tr, style: const TextStyle(color: Colors.black54)),
              Text(money(Wallet.bal), style: GoogleFonts.notoKufiArabic(fontSize: 30, fontWeight: FontWeight.w900, color: kBlack)),
            ]),
          ),
          const SizedBox(height: 8),
          Text('رصيد استخدام داخل أجرلي تدفع منه نشر وتثبيت وترويج وتجديد إعلاناتك. غير قابل للسحب النقدي أو التحويل لشخص آخر.'.tr, style: TextStyle(color: hint, fontSize: 12)),
          const SizedBox(height: 16),
          Text('اشحن رصيدك'.tr, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final n in walletPacks)
            Card(child: ListTile(leading: const Text('💳', style: TextStyle(fontSize: 22)), title: Text(money(n), style: const TextStyle(fontWeight: FontWeight.w800)), trailing: const Icon(Icons.chevron_left), onTap: () => _top(n))),
          const SizedBox(height: 16),
          Text('شحن بكود'.tr, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          TextField(controller: _code, textDirection: TextDirection.ltr, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(hintText: 'EJ-XXXX-XXXX')),
          const SizedBox(height: 8),
          SizedBox(height: 48, child: FilledButton(onPressed: _busy ? null : _redeem, child: Text('شحن'.tr))),
          Text('اشتر كود الشحن من أجرلي أو من مكتب معتمد، واكتبه هنا ينضاف المبلغ لرصيدك.'.tr, style: TextStyle(color: hint, fontSize: 12)),
          const SizedBox(height: 16),
          Text('آخر الحركات'.tr, style: const TextStyle(fontWeight: FontWeight.w800)),
          if (Wallet.tx.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text('ماكو حركات بعد'.tr, style: TextStyle(color: hint))),
          for (final t in Wallet.tx)
            Builder(builder: (_) {
              final d = num.tryParse('${t['d']}') ?? 0, ts = DateTime.fromMillisecondsSinceEpoch((num.tryParse('${t['ts']}') ?? 0).toInt());
              return ListTile(
                title: Text((_wk['${t['k']}'] ?? '${t['k']}').tr),
                subtitle: Text('${ts.year}/${ts.month}/${ts.day}${'${t['n'] ?? ''}'.isNotEmpty ? ' · ${t['n']}' : ''}'),
                trailing: Text('${d > 0 ? '+' : ''}${money(d)}', style: TextStyle(fontWeight: FontWeight.w800, color: d > 0 ? Colors.green : Colors.redAccent)),
              );
            }),
        ]),
      ),
    );
  }
}

// ---------- «روّج إعلانك»

class PromoteScreen extends StatefulWidget {
  const PromoteScreen({super.key});
  @override
  State<PromoteScreen> createState() => _PromoteScreenState();
}

class _PromoteScreenState extends State<PromoteScreen> with WidgetsBindingObserver, _PayResume {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCfg().then((_) => mounted ? setState(() {}) : null);
    payCheck(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void onPaid() => setState(() {});

  int _bs(Prop p) => (num.tryParse('${p.raw['bs'] ?? ''}') ?? 0).toInt();

  Future<void> _sheet(Prop p) async {
    final now = DateTime.now().millisecondsSinceEpoch, bs = _bs(p);
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) {
        Widget opt(String ic, String t, String d, num price, num days, bool on, bool pend, VoidCallback go) => Card(
              color: on ? kYellow.withValues(alpha: .18) : null,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Text(ic, style: const TextStyle(fontSize: 28)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.tr, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(d.tr, style: const TextStyle(fontSize: 12)),
                      Text('${money(price)} · ⏱ ${days > 0 ? '$days ${'أيام'.tr}' : 'بدون مدة محددة'.tr}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                    onPressed: on || pend ? null : go,
                    child: Text((on ? '✓ مفعّل' : pend ? '⏳ قيد المراجعة' : 'اطلب الآن').tr, style: const TextStyle(fontSize: 12)),
                  ),
                ]),
              ),
            );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('ترويج الإعلان'.tr, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text(p.title, style: TextStyle(color: Theme.of(c).hintColor)),
              const SizedBox(height: 10),
              opt('📌', 'التثبيت بأعلى الواجهة', 'يظهر إعلانك أول القائمة وبالشريط المميز', pinPrice, pinDays, p.pinned, '${p.raw['pq'] ?? ''}'.isNotEmpty, () async {
                Navigator.pop(c);
                if (await pay(context, pid: p.id, kind: 'pin') && mounted) setState(() {});
              }),
              const SizedBox(height: 10),
              Text('🚀 ${'ترويج بالأيام'.tr}', style: const TextStyle(fontWeight: FontWeight.w800)),
              Text('يظهر إعلانك أول القائمة مع شارة مميز'.tr, style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 6),
              if (bs > now)
                Text('🚀 ${'إعلانك مروّج حالياً · ينتهي بعد'.tr} ${((bs - now) / 86400000).ceil()} ${'يوم'.tr}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w700))
              else
                for (final d in const [5, 10, 30])
                  Card(
                    child: ListTile(
                      leading: const Text('🚀', style: TextStyle(fontSize: 22)),
                      title: Text('$d ${'يوم'.tr}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(money(boostPrice(d))),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: () async {
                        Navigator.pop(c);
                        if (await pay(context, pid: p.id, kind: 'promo', xt: {'tbl': 'p', 'plan': d}) && mounted) setState(() {});
                      },
                    ),
                  ),
              const SizedBox(height: 6),
              Text('الدفع إلكتروني ويتفعّل فوراً بعد الدفع.'.tr, style: TextStyle(color: Theme.of(c).hintColor, fontSize: 12)),
            ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: ListenableBuilder(
          listenable: Listings.instance,
          builder: (context, _) {
            final l = Listings.instance.all.where((p) => p.owner == Api.myPhone).toList(), now = DateTime.now().millisecondsSinceEpoch;
            return ListView(padding: const EdgeInsets.all(16), children: [
              _h(context, 'روّج إعلانك', 'اختار الإعلان اللي تريد تروّجه أو تثبته بأعلى الواجهة'),
              if (l.isEmpty)
                EmptyState(
                  icon: Icons.rocket_launch_outlined,
                  color: const Color(0xFFF2662B),
                  title: 'ما عندك إعلانات بعد',
                  sub: 'أضف عقارك وبعدها روّجه حتى يوصل لناس أكثر',
                  action: 'أضف عقار',
                  onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PostScreen())),
                ),
              for (final p in l)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _sheet(p),
                    child: Row(children: [
                      SizedBox(width: 100, height: 84, child: Img(p.thumb)),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(money(p.price), style: TextStyle(color: Theme.of(context).hintColor)),
                            Wrap(spacing: 6, children: [
                              if (p.pinned) Text('📌 ${'مثبّت'.tr}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                              if (_bs(p) > now) Text('🚀 ${'مروّج'.tr}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.green)),
                            ]),
                          ]),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(80, 40)), onPressed: () => _sheet(p), child: Text('🚀 ${'روّج'.tr}')),
                      ),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      );
}

// ---------- «تخفيض بالفيديو»

class EarnScreen extends StatefulWidget {
  const EarnScreen({super.key});
  @override
  State<EarnScreen> createState() => _EarnScreenState();
}

class _EarnScreenState extends State<EarnScreen> {
  String? _code;
  num _pct = 0;
  bool _loading = true, _shown = false, _busy = false;
  int _i = 0, _cd = 5;
  VideoPlayerController? _v;

  List<String> get _list => _adv.isEmpty ? const ['demo', 'demo'] : _adv;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _loadCfg();
    final p = await SharedPreferences.getInstance();
    try {
      final v = jsonDecode(p.getString('ejari_vc') ?? 'null');
      if (v is Map && (num.tryParse('${v['exp']}') ?? 0) > DateTime.now().millisecondsSinceEpoch) {
        _code = '${v['c']}';
        _pct = num.tryParse('${v['pct']}') ?? 0;
      }
    } catch (_) {}
    _loading = false;
    if (mounted) setState(() {});
    if (_code == null) _play();
  }

  Future<void> _play() async {
    final a = _list[_i];
    _v?.dispose();
    _v = null;
    if (a == 'demo') {
      _cd = 5;
      setState(() {});
      while (_cd > 0 && mounted) {
        await Future.delayed(const Duration(seconds: 1));
        if (!mounted) return;
        setState(() => _cd--);
      }
      _next();
      return;
    }
    final c = VideoPlayerController.networkUrl(Uri.parse(a));
    _v = c;
    try {
      await c.initialize();
      await c.setVolume(0);
      c.addListener(() {
        if (c.value.isInitialized && !c.value.isPlaying && c.value.position >= c.value.duration && c.value.duration > Duration.zero) {
          c.removeListener(() {});
          if (_v == c) _next();
        }
        if (mounted) setState(() {});
      });
      await c.play();
    } catch (_) {
      _next();
    }
    if (mounted) setState(() {});
  }

  Future<void> _next() async {
    if (!mounted) return;
    _i++;
    if (_i < _list.length) return _play();
    if (_busy) return;
    _busy = true;
    Map r = {};
    try {
      final x = await sb.rpc('vid_claim');
      if (x is Map) r = x;
    } catch (_) {}
    _busy = false;
    if ((r['ok'] == true || r['ok'] == 1) || (r['err'] == 'wait' && r['code'] != null)) {
      _code = '${r['code']}';
      _pct = num.tryParse('${r['pct']}') ?? 0;
      (await SharedPreferences.getInstance()).setString(
          'ejari_vc', jsonEncode({'c': _code, 'pct': _pct, 'exp': num.tryParse('${r['exp']}') ?? DateTime.now().millisecondsSinceEpoch + 86400000}));
    } else {
      _i = 0;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text((r['err'] == 'off'
                    ? 'التخفيض غير متاح حالياً'
                    : r['err'] == 'early'
                        ? 'شاهد الفيديو كاملاً حتى تحصل على الكود'
                        : r['err'] == 'wait'
                            ? 'استلمت كود التخفيض اليوم، يتجدد بعد 24 ساعة'
                            : 'تعذر إصدار الكود، حاول لاحقاً')
                .tr)));
      }
    }
    _v?.dispose();
    _v = null;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _v?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_code != null) {
      return Scaffold(
        appBar: AppBar(),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          _h(context, 'تخفيض بالفيديو'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(children: [
                Text('${'كودك يعطيك خصم'.tr} $_pct% ${'على أول دفعة (نشر أو تثبيت أو ترويج أو تجديد) خلال 24 ساعة، ويُطبَّق تلقائياً.'.tr}', textAlign: TextAlign.center),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
                  decoration: BoxDecoration(border: Border.all(color: kYellow, width: 2), borderRadius: BorderRadius.circular(14)),
                  child: _shown
                      ? SelectableText(_code!, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 3))
                      : Text('••••••', style: TextStyle(fontSize: 24, color: Theme.of(context).hintColor)),
                ),
                if (!_shown) TextButton(onPressed: () => setState(() => _shown = true), child: Text('كشف الكود'.tr)),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PostScreen())), child: Text('انشر الآن'.tr)),
                ),
              ]),
            ),
          ),
        ]),
      );
    }
    final v = _v, demo = _list[_i.clamp(0, _list.length - 1)] == 'demo';
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(children: [
          Row(children: [
            IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, color: Colors.white)),
            Expanded(
              child: Text('${'شاهد الإعلانات كاملة لتحصل على كود تخفيض'.tr} (${(_i + 1).clamp(1, _list.length)}/${_list.length})',
                  style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
            ),
            const SizedBox(width: 48),
          ]),
          Expanded(
            child: Center(
              child: demo
                  ? Text('$_cd', style: const TextStyle(color: Colors.white, fontSize: 64, fontWeight: FontWeight.w900))
                  : v != null && v.value.isInitialized
                      ? AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v))
                      : const CircularProgressIndicator(),
            ),
          ),
          if (!demo && v != null && v.value.isInitialized) ...[
            VideoProgressIndicator(v, allowScrubbing: false, colors: const VideoProgressColors(playedColor: kYellow)),
            Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF222222), foregroundColor: Colors.white),
                  onPressed: () => setState(() => v.setVolume(v.value.volume > 0 ? 0 : 1)),
                  icon: Icon(v.value.volume > 0 ? Icons.volume_off : Icons.volume_up),
                  label: Text((v.value.volume > 0 ? 'كتم الصوت' : 'تشغيل الصوت').tr),
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

// ---------- «طلبات العائلة الخاصة»

class AppsScreen extends StatefulWidget {
  const AppsScreen({super.key});
  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends State<AppsScreen> {
  List<Map<String, dynamic>> _l = [];
  bool _loading = true;
  static const _aps = {
    'new': ('أُرسل', Color(0xFFF59E0B)),
    'hold': ('قيد الدراسة', Color(0xFFF59E0B)),
    'int': ('تم قبول طلبك', Color(0xFF22C55E)),
    'chosen': ('تم اختيارك', Color(0xFF22C55E)),
    'no': ('مرفوض', Color(0xFFEF4444)),
  };
  static const _inc = ['أقل من 500 ألف', '500 – 750 ألف', '750 ألف – مليون', 'أكثر من مليون'];
  static const _reasons = ['عدد الأفراد أكبر من المطلوب', 'الدخل أقل من المطلوب', 'تم اختيار مستأجر آخر', 'سبب آخر'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await sb.from('apps').select('data');
      _l = [for (final x in r) Map<String, dynamic>.from(x['data'] as Map)]..sort((a, b) => ((b['ts'] as num?) ?? 0).compareTo((a['ts'] as num?) ?? 0));
    } catch (_) {}
    _loading = false;
    if (mounted) setState(() {});
  }

  Prop? _p(Map a) => Listings.instance.all.where((p) => p.id == '${a['pid']}').firstOrNull;

  int _score(Map a, Prop? p) {
    var s = 100;
    final mm = num.tryParse('${p?.raw['mm'] ?? ''}') ?? 99, mi = num.tryParse('${p?.raw['mi'] ?? ''}') ?? 0;
    if ((num.tryParse('${a['fam']}') ?? 0) > (mm == 0 ? 99 : mm)) s -= 40;
    if ((num.tryParse('${a['sal']}') ?? 0) < mi) s -= 40;
    if ('${a['job'] ?? ''}'.trim().isEmpty) s -= 20;
    return s;
  }

  Future<void> _set(Map<String, dynamic> a, String st, [String rs = '']) async {
    final d = {...a, 'st': st, 'rs': rs};
    try {
      await sb.from('apps').update({'data': d}).eq('id', '${a['id']}');
      await sb.from('notifs').insert({
        'id': '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${a['id'].hashCode.abs().toRadixString(36)}',
        'data': {'k': 'as', 'to': a['u'], 'from': Api.myPhone, 'pid': a['pid'], 't': st, 'ts': DateTime.now().millisecondsSinceEpoch},
      });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الحفظ، تأكد من الإنترنت'.tr)));
    }
    _load();
  }

  Future<void> _no(Map<String, dynamic> a) async {
    final i = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('سبب الرفض'.tr, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          for (var k = 0; k < _reasons.length; k++) ListTile(title: Text(_reasons[k].tr), onTap: () => Navigator.pop(c, k)),
        ]),
      ),
    );
    if (i != null) _set(a, 'no', _reasons[i]);
  }

  Future<void> _cancel(Map a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text('سحب الطلب؟'.tr),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text('لا'.tr)), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('اسحب'.tr))],
      ),
    );
    if (ok != true) return;
    try {
      await sb.from('apps').delete().eq('id', '${a['id']}');
    } catch (_) {}
    _load();
  }

  Widget _pill(Map a) {
    final x = _aps['${a['st']}'] ?? _aps['new']!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: x.$2.withValues(alpha: .15), borderRadius: BorderRadius.circular(10)),
      child: Text(x.$1.tr, style: TextStyle(color: x.$2, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = Api.myPhone, hint = Theme.of(context).hintColor;
    final inc = _l.where((a) => a['lo'] == me).toList(), mine = _l.where((a) => a['u'] == me).toList();
    return Scaffold(
      appBar: AppBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          _h(context, 'طلبات العائلة الخاصة'),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (!_loading && inc.isEmpty && mine.isEmpty)
            const EmptyState(icon: Icons.person_outline, color: Color(0xFF2E9BD6), title: 'ماكو طلبات هسة', sub: 'أي طلب على عقار عائلة خاصة يطلع هنا'),
          if (inc.isNotEmpty) Text('طلبات على عقاراتي'.tr, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          for (final a in inc)
            Builder(builder: (_) {
              final p = _p(a), sc = _score(a, p), col = sc >= 80 ? const Color(0xFF22C55E) : sc >= 50 ? const Color(0xFFF59E0B) : const Color(0xFFEF4444);
              final st = '${a['st']}', ph = '${a['ph'] ?? ''}';
              final sal = int.tryParse('${a['sal']}') ?? -1;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('${a['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800))),
                      Text('${'ملاءمة'.tr} $sc%', style: TextStyle(color: col, fontWeight: FontWeight.w800, fontSize: 12)),
                      const SizedBox(width: 6),
                      _pill(a),
                    ]),
                    Text(p?.title ?? '', style: TextStyle(color: hint)),
                    Text('${a['fam']} ${'أفراد'.tr} · ${sal >= 0 && sal < _inc.length ? _inc[sal].tr : ''} · ${a['job'] ?? ''}', style: TextStyle(color: hint)),
                    if ('${a['rs'] ?? ''}'.isNotEmpty) Text('${'السبب'.tr}: ${a['rs']}', style: TextStyle(color: hint)),
                    if ((st == 'int' || st == 'chosen') && ph.isNotEmpty)
                      Row(children: [
                        Expanded(child: OutlinedButton.icon(onPressed: () => openUrl('tel:$ph'), icon: const Icon(Icons.call), label: Text(ph, textDirection: TextDirection.ltr))),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
                            onPressed: () => openUrl(waLink(ph)),
                            icon: const Icon(Icons.chat),
                            label: Text('واتساب'.tr),
                          ),
                        ),
                      ]),
                    if (st != 'chosen' && st != 'no')
                      Row(children: [
                        Expanded(child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 42)), onPressed: () => _set(a, 'int'), child: Text('قبول'.tr))),
                        const SizedBox(width: 6),
                        Expanded(child: OutlinedButton(onPressed: () => _set(a, 'hold'), child: Text('انتظار'.tr))),
                        const SizedBox(width: 6),
                        Expanded(child: OutlinedButton(onPressed: () => _no(a), child: Text('رفض'.tr, style: const TextStyle(color: Colors.redAccent)))),
                      ]),
                    if (st == 'int')
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: () => _set(a, 'chosen'), child: Text('اختيار هذا المستأجر'.tr)),
                      ),
                  ]),
                ),
              );
            }),
          if (mine.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('طلباتي'.tr, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ],
          for (final a in mine)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Expanded(child: Text(_p(a)?.title ?? 'عقار محذوف'.tr, style: const TextStyle(fontWeight: FontWeight.w800))), _pill(a)]),
                  if ('${a['rs'] ?? ''}'.isNotEmpty) Text('${'السبب'.tr}: ${a['rs']}', style: TextStyle(color: hint)),
                  if (a['st'] == 'int' || a['st'] == 'chosen') Text('تم قبول طلبك، المؤجر راح يتواصل ويّاك على رقمك'.tr, style: const TextStyle(color: Colors.green)),
                  Align(alignment: AlignmentDirectional.centerStart, child: TextButton(onPressed: () => _cancel(a), child: Text('سحب الطلب'.tr, style: const TextStyle(color: Colors.redAccent)))),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}
