import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/i18n.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/places.dart';
import '../core/theme.dart';
import 'more_sections.dart';
import 'stories.dart';
import 'widgets.dart';

// Labels copied from the web app (MKC, MKS, CRF, CRG, CRC, CRPL, CROG, JTY, JWT).
const kMarketCats = {'furn': '🛋️ أثاث', 'elec': '🔌 أجهزة كهربائية', 'phone': '📱 موبايلات وإلكترونيات', 'kids': '🧸 ملابس وأطفال', 'tools': '🛠️ أدوات ومعدات', 'other': '📦 أخرى'};
const kMarketCond = {'n': 'جديد تقريباً', 'g': 'مستعمل بحالة جيدة', 'r': 'يحتاج صيانة'};
const kFuel = {'b': 'بنزين', 'd': 'ديزل', 'h': 'هايبرد', 'e': 'كهرباء'};
const kGear = {'a': 'أوتوماتيك', 'm': 'عادي'};
const kCarCond = {'f': 'فحص كامل', 'i': 'وارد', 'c': 'مصدوم'};
const kPlate = {'p': 'خصوصي', 't': 'أجرة', 'l': 'حمل'};
const kOrigin = {'us': 'أمريكي', 'gc': 'خليجي', 'kr': 'كوري', 'cn': 'صيني', 'eu': 'أوروبي', 'ia': 'وكالة عراقية'};
const kJobType = {'f': 'دوام كامل', 'p': 'دوام جزئي', 'c': 'عقد'};
const kWorkplace = {'school': 'مدرسة', 'clinic': 'عيادة / مستشفى', 'company': 'شركة', 'shop': 'محل / مطعم', 'factory': 'مصنع / ورشة', 'other': 'أخرى'};

String _s(Object? v) => v == null ? '' : '$v';
List<String> _photos(Map m) => [for (final x in (m['ph'] as List? ?? const [])) '$x'];

/// One item of the market, cars or jobs sections, as the list RPCs return it.
class Item {
  final String kind; // m market, c cars, j jobs
  final Map<String, dynamic> d;
  Item(this.kind, this.d);
  String get id => _s(d['id']);
  String get title => kind == 'c' ? [_s(d['mk']), _s(d['md']), _s(d['yr'])].where((e) => e.isNotEmpty).join(' ') : _s(d['t']);
  String get desc => _s(d['d']);
  String get owner => _s(d['u']);
  String get phone => _s(d['cp']).isNotEmpty ? _s(d['cp']) : _s(d['ph2']).isNotEmpty ? _s(d['ph2']) : owner;
  List<String> get photos => kind == 'j' ? [if (_s(d['cover']).isNotEmpty) _s(d['cover'])] : _photos(d);
  String get video => _s(d['vd']);
  bool get sold => _s(d['st']) == 's';
  bool get negotiable => _s(d['neg']) == '1';
  String get place => [_s(d['g']), _s(d['ar'])].where((e) => e.isNotEmpty).join(' · ');
  String get price {
    if (kind == 'j') return _s(d['sal']);
    final p = num.tryParse(_s(d['p'])) ?? 0;
    if (kind == 'c' && _s(d['cu']) == 'u') return '\$${money(p).replaceAll(' د.ع', '')}';
    return money(p);
  }

  String get badge => switch (kind) {
        'm' => kMarketCats[_s(d['c'])] ?? '',
        'c' => kFuel[_s(d['fu'])] ?? '',
        _ => kJobType[_s(d['ty'])] ?? kJobType['f']!,
      };

  List<List<String>> get facts {
    final f = <List<String>>[];
    void add(String k, String v) {
      if (v.isNotEmpty) f.add([k, v]);
    }

    if (kind == 'm') {
      add('القسم', kMarketCats[_s(d['c'])] ?? '');
      add('الحالة', kMarketCond[_s(d['cd'])] ?? '');
    } else if (kind == 'c') {
      add('الشركة', _s(d['mk']));
      add('الموديل', _s(d['md']));
      add('السنة', _s(d['yr']));
      if ((num.tryParse(_s(d['km'])) ?? 0) > 0) add('العداد', '${money(num.parse(_s(d['km']))).replaceAll(' د.ع', '')} كم');
      add('الوقود', kFuel[_s(d['fu'])] ?? '');
      add('القير', kGear[_s(d['gb'])] ?? '');
      add('الحالة', kCarCond[_s(d['cd'])] ?? '');
      add('اللون', _s(d['cl']));
      add('المنشأ', kOrigin[_s(d['og'])] ?? '');
      add('اللوحة', kPlate[_s(d['pl'])] ?? '');
    } else {
      add('الجهة', _s(d['co']));
      add('نوع العمل', kWorkplace[_s(d['wt'])] ?? '');
      add('نوع الدوام', kJobType[_s(d['ty'])] ?? '');
      add('الراتب', _s(d['sal']));
    }
    add('المكان', place);
    return f;
  }
}

Future<List<Item>> loadItems(String kind, {String? cat, String? q, int off = 0}) async {
  final fn = {'m': 'market_list', 'c': 'cars_list', 'j': 'jobs_list'}[kind]!;
  final params = <String, dynamic>{'p_q': (q ?? '').isEmpty ? null : q, 'p_off': off};
  if (kind == 'm') params['p_cat'] = cat;
  if (kind == 'c') params['p_fu'] = cat;
  if (kind == 'j') params['p_ty'] = cat;
  final r = await sb.rpc(fn, params: params);
  return [if (r is List) for (final x in r) if (x is Map) Item(kind, Map<String, dynamic>.from(x))];
}

// ---------------- hub

class SectionsScreen extends StatelessWidget {
  const SectionsScreen({super.key});

  static const _grad = [
    [0xFFFF8A3D, 0xFFD9480F], [0xFFB26BFF, 0xFF6A2FD6], [0xFF8B5CF6, 0xFF5B21B6], [0xFF2EC4C4, 0xFF14858F], [0xFF4FA3F7, 0xFF2266D6],
    [0xFF7C8DB5, 0xFF4A5878], [0xFF4CC27A, 0xFF1E8E4E], [0xFFFF6B6B, 0xFFD92D20], [0xFFF78FB3, 0xFFD94F8A],
  ];

  @override
  Widget build(BuildContext context) {
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    final tiles = <(String, IconData, VoidCallback)>[
      ('السيارات', Icons.directions_car_outlined, () => push(const ItemsScreen(kind: 'c'))),
      ('السوق', Icons.storefront_outlined, () => push(const ItemsScreen(kind: 'm'))),
      ('الوظائف', Icons.work_outline, () => push(const ItemsScreen(kind: 'j'))),
      ('الخدمات والفنيين', Icons.handyman_outlined, () => push(const ServicesScreen())),
      ('التوصيل', Icons.delivery_dining_outlined, () => push(const DeliveryScreen())),
      ('الخطوط', Icons.route_outlined, () => push(const LinesScreen())),
      ('24 ساعة', Icons.schedule_outlined, () => push(const Places24Screen())),
      ('طلبات السكن', Icons.house_outlined, () => push(const WantsScreen())),
      ('ريلز العقارات', Icons.slow_motion_video, () => push(const ReelsScreen())),
    ];
    return Scaffold(
      appBar: AppBar(title: Text('الأقسام'.tr, style: GoogleFonts.notoKufiArabic(fontWeight: FontWeight.w800))),
      body: GridView.count(
        crossAxisCount: 2,
        padding: const EdgeInsets.all(16),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.35,
        children: [
          for (var i = 0; i < tiles.length; i++)
            Material(
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: Ink(
                decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(_grad[i % _grad.length][0]), Color(_grad[i % _grad.length][1])])),
                child: InkWell(
                  onTap: tiles[i].$3,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0x33FFFFFF), border: Border.all(color: const Color(0x66FFFFFF), width: 1.5)),
                      child: Icon(tiles[i].$2, color: Colors.white, size: 26),
                    ),
                    const SizedBox(height: 10),
                    Text(tiles[i].$1.tr, textAlign: TextAlign.center, style: GoogleFonts.notoKufiArabic(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------- list

class ItemsScreen extends StatefulWidget {
  final String kind;
  const ItemsScreen({super.key, required this.kind});
  @override
  State<ItemsScreen> createState() => _ItemsScreenState();
}

class _ItemsScreenState extends State<ItemsScreen> {
  List<Item> _l = [];
  bool _loading = true, _more = false;
  String? _err, _cat;
  String _q = '';

  String get _title => const {'m': 'السوق', 'c': 'السيارات', 'j': 'الوظائف'}[widget.kind]!;
  Map<String, String> get _cats => switch (widget.kind) { 'm' => kMarketCats, 'c' => kFuel, _ => kJobType };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final r = await loadItems(widget.kind, cat: _cat, q: _q, off: more ? _l.length : 0);
      _l = more ? [..._l, ...r] : r;
      _more = r.length >= 60;
    } catch (_) {
      _err = 'تعذر التحميل. اسحب للتحديث';
    }
    if (mounted) setState(() => _loading = false);
  }

  bool _vid = false;
  List<Item> get _view => _vid ? _l.where((e) => e.video.isNotEmpty).toList() : _l;

  void _add() {
    if (!Api.signedIn) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('سجّل دخولك من «حسابي» حتى تنشر'.tr)));
      return;
    }
    final w = widget.kind == 'm'
        ? const MarketPostScreen()
        : widget.kind == 'c'
            ? const CarPostScreen()
            : const JobPostScreen();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => w)).then((_) => _load());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(children: [
                  Expanded(child: Text(_title.tr, style: GoogleFonts.notoKufiArabic(fontSize: 26, fontWeight: FontWeight.w800, color: Theme.of(context).brightness == Brightness.dark ? kYellow : const Color(0xFF7A6200)))),
                  FilledButton.icon(
                    onPressed: _add,
                    icon: const Icon(Icons.add_circle_outline),
                    label: Text((widget.kind == 'j' ? 'انشر وظيفة' : widget.kind == 'm' ? 'بيع غرضك' : 'بيع سيارتك').tr),
                  ),
                ]),
              ),
            ),
            if (widget.kind == 'm')
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Material(
                    color: kYellow,
                    borderRadius: BorderRadius.circular(22),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: () => setState(() => _vid = !_vid),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(children: [
                          Icon(_vid ? Icons.close : Icons.videocam_outlined, color: const Color(0xFF121212), size: 28),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('ريلز سوق الجمعة'.tr, style: GoogleFonts.notoKufiArabic(fontWeight: FontWeight.w800, fontSize: 17, color: const Color(0xFF121212))),
                              Text((_vid ? 'رجوع لكل الإعلانات' : 'شاهد فيديوهات المعروضات').tr, style: const TextStyle(color: Color(0xFF121212))),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: TextField(
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(prefixIcon: Icon(Icons.search), hintText: (widget.kind == 'm' ? 'ابحث عن غرض...' : 'ابحث').tr),
                  onSubmitted: (v) {
                    _q = v.trim();
                    _load();
                  },
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 48,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                  for (final e in {null: 'الكل', ..._cats}.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                      child: ChoiceChip(
                        label: Text(e.value.tr),
                        selected: _cat == e.key,
                        showCheckmark: false,
                        onSelected: (_) {
                          _cat = e.key;
                          _load();
                        },
                      ),
                    ),
                ]),
              ),
            ),
            if (_loading && _l.isEmpty)
              const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
            else if (_err != null && _l.isEmpty)
              SliverFillRemaining(child: Center(child: Text(_err!)))
            else if (_view.isEmpty)
              SliverFillRemaining(child: Center(child: Text('ماكو إعلانات هنا بعد'.tr)))
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 100),
                sliver: SliverList.builder(
                  itemCount: _view.length + (_more && !_vid ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (i == _view.length) {
                      if (!_loading) _load(more: true);
                      return const Center(child: CircularProgressIndicator());
                    }
                    return Padding(padding: const EdgeInsets.only(bottom: 14), child: _ItemCard(_view[i]));
                  },
                ),
              ),
          ]),
        ),
      );
}

class _ItemCard extends StatelessWidget {
  final Item it;
  const _ItemCard(this.it);
  @override
  Widget build(BuildContext context) {
    final ph = it.photos;
    Widget pill(Widget c, Color bg, {Color? border}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999), border: border == null ? null : Border.all(color: border, width: 1.5)),
          child: c,
        );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ItemDetail(it))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(fit: StackFit.expand, children: [
              ph.isEmpty
                  ? Container(color: kYellow.withValues(alpha: .18), child: Icon(it.kind == 'j' ? Icons.work_outline : Icons.image_outlined, size: 48))
                  : Img(ph.first),
              if (it.badge.isNotEmpty)
                Positioned(top: 14, right: 14, child: pill(Text(it.badge.tr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)), const Color(0xCC121212))),
              if (it.sold)
                Positioned(top: 14, left: 14, child: pill(Text('تم البيع'.tr, style: const TextStyle(color: Colors.white, fontSize: 12)), Colors.blueGrey)),
              if (it.price.isNotEmpty)
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 10)]),
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: it.price, style: GoogleFonts.notoKufiArabic(fontSize: 16, fontWeight: FontWeight.w800, color: const Color(0xFF121212))),
                      if (it.negotiable) TextSpan(text: ' · ${'قابل للتفاوض'.tr}', style: const TextStyle(fontSize: 12, color: Color(0xFF121212))),
                    ])),
                  ),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              pill(
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.location_on_outlined, size: 15, color: kYellow),
                  const SizedBox(width: 4),
                  Text((it.place.isEmpty ? 'كركوك' : it.place).tr, style: const TextStyle(color: kYellow, fontWeight: FontWeight.w800)),
                ]),
                const Color(0xFF121212),
                border: kYellow,
              ),
              const SizedBox(height: 8),
              Text(it.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: GoogleFonts.notoKufiArabic(fontSize: 18, fontWeight: FontWeight.w800)),
              if (it.kind == 'm' && kMarketCond['${it.d['cd'] ?? ''}'] != null) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(color: kYellow.withValues(alpha: .1), borderRadius: BorderRadius.circular(999), border: Border.all(color: kYellow.withValues(alpha: .5))),
                  child: Text(kMarketCond['${it.d['cd']}']!.tr, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

class ItemDetail extends StatelessWidget {
  final Item it;
  const ItemDetail(this.it, {super.key});

  Future<void> _go(BuildContext context, Uri u) async {
    if (!await launchUrl(u, mode: LaunchMode.externalApplication) && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ما تكدر تفتح هذا الرابط على هذا الجهاز'.tr)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ph = it.photos, th = Theme.of(context);
    final intl = it.phone.startsWith('0') ? '964${it.phone.substring(1)}' : it.phone;
    return Scaffold(
      appBar: AppBar(title: Text(it.title, overflow: TextOverflow.ellipsis)),
      body: ListView(padding: const EdgeInsets.only(bottom: 100), children: [
        if (ph.isNotEmpty) SizedBox(height: 300, child: PageView(children: [for (final u in ph) Img(u)])),
        if (it.video.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: OutlinedButton.icon(onPressed: () => _go(context, Uri.parse(it.video)), icon: const Icon(Icons.play_circle_outline), label: Text('شوف الفيديو'.tr)),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (it.price.isNotEmpty) Text(it.price, style: th.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            if (it.negotiable) Text('قابل للتفاوض'.tr, style: TextStyle(color: th.hintColor)),
            if (it.sold) Text('تم البيع'.tr, style: TextStyle(color: Colors.blueGrey, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(it.title, style: th.textTheme.titleLarge),
            const SizedBox(height: 12),
            Card(
              child: Column(children: [
                for (final f in it.facts) ListTile(dense: true, title: Text(f[0], style: TextStyle(color: th.hintColor)), trailing: Text(f[1], style: th.textTheme.bodyLarge)),
              ]),
            ),
            if (it.desc.isNotEmpty) ...[
              const SizedBox(height: 14),
              SelectableText(it.desc, style: th.textTheme.bodyLarge?.copyWith(height: 1.6)),
            ],
          ]),
        ),
      ]),
      bottomNavigationBar: it.phone.length < 11 || it.sold
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(children: [
                  Expanded(child: FilledButton.icon(icon: const Icon(Icons.call), label: Text('اتصال'.tr), onPressed: () => _go(context, Uri.parse('tel:${it.phone}')))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.white),
                      icon: const Icon(Icons.chat),
                      label: Text('واتساب'.tr),
                      onPressed: () => _go(context, Uri.parse('https://wa.me/$intl?text=${Uri.encodeComponent('مرحبا، بخصوص إعلانك على أجرلي: ${it.title}')}')),
                    ),
                  ),
                ]),
              ),
            ),
    );
  }
}

// ---------------- post to the market

class MarketPostScreen extends StatefulWidget {
  const MarketPostScreen({super.key});
  @override
  State<MarketPostScreen> createState() => _MarketPostScreenState();
}

class _MarketPostScreenState extends State<MarketPostScreen> {
  final _t = TextEditingController(), _p = TextEditingController(), _d = TextEditingController();
  String _c = '', _cd = 'g', _ar = '';
  bool _neg = false, _busy = false;
  final List<XFile> _ph = [];

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m.tr)));

  Future<void> _send() async {
    if (_t.text.trim().length < 3) return _snack('اكتب اسم الغرض');
    if (_c.isEmpty) return _snack('اختار القسم');
    final price = int.tryParse(_p.text.trim());
    if (price == null || price < 0) return _snack('اكتب السعر بالأرقام');
    if (_ph.isEmpty) return _snack('أضف صورة وحدة على الأقل');
    setState(() => _busy = true);
    try {
      final urls = [for (final f in _ph) await Api.upload(await f.readAsBytes(), 'jpg', 'image/jpeg')];
      final r = await sb.rpc('market_add', params: {
        'p': {'t': _t.text.trim(), 'c': _c, 'p': price, 'neg': _neg ? 1 : 0, 'cd': _cd, 'ar': _ar, 'd': _d.text.trim(), 'ph': urls, 'vd': ''}
      });
      final d = r is Map ? r : const {};
      if (d['ok'] case true || 1) {
        _snack('تم نشر إعلانك بالسوق');
        if (mounted) Navigator.of(context).pop();
        return;
      }
      _snack(d['err'] == 'limit' ? 'وصلت للحد (5 إعلانات فعالة)' : d['err'] == 'auth' ? 'سجّل دخولك حتى تنشر' : 'تعذر النشر، تأكد من البيانات وحاول مرة ثانية');
    } catch (_) {
      _snack('تعذر النشر، تأكد من الإنترنت');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('أضف للسوق'.tr)),
        body: AbsorbPointer(
          absorbing: _busy,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            SizedBox(
              height: 90,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                if (_ph.length < 6)
                  OutlinedButton(
                    onPressed: () async {
                      final l = await ImagePicker().pickMultiImage(maxWidth: 1400, maxHeight: 1400, imageQuality: 80, limit: 6 - _ph.length);
                      setState(() => _ph.addAll(l.take(6 - _ph.length)));
                    },
                    child: const Icon(Icons.add_a_photo_outlined),
                  ),
                for (var i = 0; i < _ph.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: GestureDetector(
                      onLongPress: () => setState(() => _ph.removeAt(i)),
                      child: ClipRRect(borderRadius: BorderRadius.circular(10), child: _Thumb(_ph[i])),
                    ),
                  ),
              ]),
            ),
            Text('اضغط مطولاً على الصورة حتى تشيلها'.tr, style: TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            TextField(controller: _t, decoration: InputDecoration(labelText: 'شنو تبيع؟'.tr)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final e in kMarketCats.entries) ChoiceChip(label: Text(e.value.tr), selected: _c == e.key, showCheckmark: false, onSelected: (_) => setState(() => _c = e.key)),
            ]),
            const SizedBox(height: 12),
            TextField(controller: _p, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'السعر (دينار)'.tr)),
            CheckboxListTile(value: _neg, onChanged: (v) => setState(() => _neg = v ?? false), title: Text('قابل للتفاوض'.tr), contentPadding: EdgeInsets.zero),
            Wrap(spacing: 8, children: [
              for (final e in kMarketCond.entries) ChoiceChip(label: Text(e.value.tr), selected: _cd == e.key, showCheckmark: false, onSelected: (_) => setState(() => _cd = e.key)),
            ]),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _ar.isEmpty ? null : _ar,
              decoration: InputDecoration(labelText: 'المنطقة'.tr),
              items: [for (final a in kAreas) DropdownMenuItem(value: a[0] as String, child: Text(a[0] as String))],
              onChanged: (v) => setState(() => _ar = v ?? ''),
            ),
            const SizedBox(height: 12),
            TextField(controller: _d, maxLines: 4, decoration: InputDecoration(hintText: 'تفاصيل (اختياري)'.tr)),
          ]),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(onPressed: _busy ? null : _send, child: _busy ? const CircularProgressIndicator() : Text('نشر الإعلان'.tr)),
          ),
        ),
      );
}

class _Thumb extends StatelessWidget {
  final XFile f;
  const _Thumb(this.f);
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: f.readAsBytes(),
        builder: (_, s) => s.hasData ? Image.memory(s.data!, width: 90, height: 90, fit: BoxFit.cover, cacheWidth: 200) : const SizedBox(width: 90),
      );
}
