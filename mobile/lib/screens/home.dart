import 'package:flutter/material.dart';

import '../core/fx.dart';
import '../core/recent.dart';
import '../core/i18n.dart';

import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/favs.dart';
import '../core/models.dart';
import '../core/places.dart';
import '../core/social.dart';
import '../core/theme.dart';
import 'detail.dart';
import 'more_sections.dart';
import 'sections.dart';
import 'settings.dart';
import 'stories.dart';
import 'web_page.dart';
import 'widgets.dart';
import 'social_screens.dart';

/// Listings, loaded once and filtered on the phone (the web app does the same).
class Listings extends ChangeNotifier {
  Listings._();
  static final instance = Listings._();
  List<Prop> all = [];
  bool loading = false;
  String? error;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      all = await Api.props();
    } catch (_) {
      error = 'تعذر تحميل الإعلانات. اسحب للتحديث';
    }
    loading = false;
    notifyListeners();
  }
}

class HomeScreen extends StatefulWidget {
  final bool favsOnly;
  const HomeScreen({super.key, this.favsOnly = false});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

// Colours and icons of the home tiles, copied from the site (HXC_, HXI_, C).
const _tileColors = {
  'house': [0xFFFF9A3C, 0xFFF2662B],
  'apt': [0xFFB57BEA, 0xFF8A4FD3],
  'annex': [0xFFF78FB3, 0xFFD94F8A],
  'shop': [0xFF4FA3F7, 0xFF2266D6],
  'store': [0xFF7C8DB5, 0xFF4A5878],
  'farm': [0xFF4CC27A, 0xFF1E8E4E],
  'land': [0xFFD9A15B, 0xFFA8652A],
  'mall': [0xFF2EC4C4, 0xFF14858F],
  'complex': [0xFF5BC0EB, 0xFF1F7FB8],
};
const _tileIcons = {
  'annex': Icons.cottage_outlined,
  'shop': Icons.storefront_outlined,
  'store': Icons.warehouse_outlined,
  'farm': Icons.grass,
  'land': Icons.map_outlined,
  'mall': Icons.local_mall_outlined,
  'complex': Icons.apartment,
};
const _typesByPurpose = {
  'rent': ['house', 'apt', 'annex', 'shop', 'store', 'farm', 'complex', 'mall'],
  'sale': ['house', 'apt', 'land', 'farm', 'shop', 'store', 'complex', 'mall'],
};
const _plural = {
  'apt': 'شقق',
  'annex': 'مشتملات',
  'house': 'بيوت',
  'farm': 'مزارع',
  'shop': 'محلات',
  'store': 'مخازن',
  'land': 'أراضي',
  'mall': 'مجمعات تجارية',
  'complex': 'مجمعات سكنية',
};

LinearGradient grad(List<int> c) =>
    LinearGradient(begin: AlignmentDirectional.topStart, end: AlignmentDirectional.bottomEnd, colors: [Color(c[0]), Color(c[1])]);

class _HomeScreenState extends State<HomeScreen> {
  String _purpose = 'rent';
  String _type = '';
  String _gov = '';
  String _city = '';
  String _q = '';
  int _minP = 0, _maxP = 0, _minRooms = 0;
  String _sort = 'new';

  @override
  void initState() {
    super.initState();
    final l = Listings.instance;
    if (l.all.isEmpty && !l.loading) l.load();
  }

  bool _place(Prop p) => (_gov.isEmpty || p.gov == _gov) && (_city.isEmpty || p.city == _city);

  List<Prop> _filtered(List<Prop> all) =>
      all.where((p) {
        if (!p.visible) return false;
        if (widget.favsOnly) return Favs.instance.has(p.id);
        if (p.purpose != _purpose) return false;
        if (_type.isNotEmpty && p.type != _type) return false;
        if (!_place(p)) return false;
        if (_q.isNotEmpty && !('${p.title} ${p.city} ${p.desc} ${kTypeNames[p.type] ?? ''}').contains(_q)) return false;
        if (_minP > 0 && p.price < _minP) return false;
        if (_maxP > 0 && p.price > _maxP) return false;
        if (_minRooms > 0 && (int.tryParse(p.rooms) ?? 0) < _minRooms) return false;
        if (_minSz > 0 && (int.tryParse(p.size) ?? 0) < _minSz) return false;
        if (_pt.isNotEmpty && p.raw['pt'] != _pt) return false;
        if (_fWa.isNotEmpty && p.raw['wa'] != _fWa) return false;
        if (_fEl.isNotEmpty && p.raw['el'] != _fEl) return false;
        if (_sd.isNotEmpty && p.raw['sd'] != _sd) return false;
        return true;
      }).toList()..sort(
        (a, b) => switch (_sort) {
          'low' => a.price.compareTo(b.price),
          'high' => b.price.compareTo(a.price),
          _ => 0,
        },
      );

  String _pt = '', _fWa = '', _fEl = '', _sd = '';
  int _minSz = 0;

  Future<void> _saveSearch() async {
    final me = Api.myPhone;
    final name = [
      if (_type.isNotEmpty) (_plural[_type] ?? _type),
      _purpose == 'rent' ? 'للإيجار' : 'للبيع',
      if (_city.isNotEmpty) _city else if (_gov.isNotEmpty) _gov,
      if (_maxP > 0) 'أقصى ${money(_maxP)}',
    ].join(' · ');
    try {
      final mine = await sb.from('searches').select('data').eq('data->>u', me);
      if (mine.length >= 10) throw 'وصلت الحد (10 عمليات بحث محفوظة)';
      if (mine.any((r) => (r['data'] as Map)['name'] == name)) throw 'هذا البحث محفوظ من قبل';
      final id = '${DateTime.now().millisecondsSinceEpoch}${(DateTime.now().microsecond % 1000)}';
      await sb.from('searches').insert({
        'id': id,
        'data': {
          'id': id, 'u': me, 'ts': DateTime.now().millisecondsSinceEpoch, 'name': name,
          'ft': _type, 'g': _gov, 'c': _city, 'max': _maxP > 0 ? '$_maxP' : '', 'min': _minP > 0 ? '$_minP' : '',
          'sz': _minSz > 0 ? '$_minSz' : '', 'pt': _pt, 'wa': _fWa, 'el': _fEl, 'sd': _sd,
        },
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم الحفظ، راح ننبهك لما ينزل إعلان يطابق'.tr)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is String ? e.tr : 'تعذر الحفظ، تأكد من الإنترنت'.tr)));
    }
  }

  Future<void> _filters() async {
    final mn = TextEditingController(text: _minP > 0 ? '$_minP' : ''), mx = TextEditingController(text: _maxP > 0 ? '$_maxP' : '');
    var purpose = _purpose, type = _type, sz = _minSz, pt = _pt, wa = _fWa, el = _fEl, sd = _sd, city = _city;
    final dark = Theme.of(context).brightness == Brightness.dark;
    int count() => Listings.instance.all.where((p) {
          if (!p.visible || p.purpose != purpose || (city.isEmpty && !_place(p))) return false;
          if (type.isNotEmpty && p.type != type) return false;
          final mi = int.tryParse(mn.text.trim()) ?? 0, ma = int.tryParse(mx.text.trim()) ?? 0;
          if (mi > 0 && p.price < mi) return false;
          if (ma > 0 && p.price > ma) return false;
          if (sz > 0 && (int.tryParse(p.size) ?? 0) < sz) return false;
          if (pt.isNotEmpty && p.raw['pt'] != pt) return false;
          if (wa.isNotEmpty && p.raw['wa'] != wa) return false;
          if (el.isNotEmpty && p.raw['el'] != el) return false;
          if (sd.isNotEmpty && p.raw['sd'] != sd) return false;
          if (city.isNotEmpty && p.city != city) return false;
          return true;
        }).length;
    Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 8), child: Text(t.tr, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)));
    Widget pill(String t, bool on, VoidCallback tap) => InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: tap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              color: on ? kYellow : kYellow.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: kYellow, width: 1.5),
            ),
            child: Text(t.tr, style: TextStyle(fontWeight: FontWeight.w700, color: on ? kBlack : null)),
          ),
        );
    Widget seg(Map<String, String> m, String v, void Function(String) set) => Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(color: dark ? const Color(0xFF262626) : const Color(0xFFE6E8EC), borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            for (final e in m.entries)
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => set(e.key),
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: v == e.key ? kYellow : null, borderRadius: BorderRadius.circular(14)),
                    child: Text(e.value.tr, style: TextStyle(fontWeight: FontWeight.w700, color: v == e.key ? kBlack : null)),
                  ),
                ),
              ),
          ]),
        );
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SizedBox(
          height: MediaQuery.of(c).size.height * .8,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(children: [
                Expanded(child: Text('تصفية الإعلانات'.tr, style: GoogleFonts.notoKufiArabic(fontSize: 22, fontWeight: FontWeight.w800))),
                IconButton.filledTonal(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)),
              ]),
            ),
            Expanded(
              child: ListView(padding: EdgeInsets.fromLTRB(18, 0, 18, 20 + MediaQuery.of(c).viewInsets.bottom), children: [
                label('العرض'),
                seg(const {'rent': 'للإيجار', 'sale': 'للبيع'}, purpose, (v) => set(() {
                      purpose = v;
                      if (!_typesByPurpose[v]!.contains(type)) type = '';
                    })),
                label('نوع العقار'),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.5,
                  children: [
                    for (final t in ['', ..._typesByPurpose[purpose]!])
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => set(() => type = t),
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: type == t ? Border.all(color: kYellow, width: 3) : null,
                            color: t.isEmpty ? kYellow : null,
                            gradient: t.isEmpty
                                ? null
                                : LinearGradient(colors: [for (final x in _tileColors[t] ?? const [0xFF9AA5B8, 0xFF6B778C]) Color(x).withValues(alpha: .75)]),
                          ),
                          child: Text((t.isEmpty ? 'الكل' : _plural[t] ?? t).tr,
                              textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, color: t.isEmpty ? kBlack : Colors.white)),
                        ),
                      ),
                  ],
                ),
                label('السعر (د.ع)'),
                Row(children: [
                  Expanded(child: TextField(controller: mn, keyboardType: TextInputType.number, onChanged: (_) => set(() {}), decoration: InputDecoration(hintText: 'أقل سعر'.tr))),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('—')),
                  Expanded(child: TextField(controller: mx, keyboardType: TextInputType.number, onChanged: (_) => set(() {}), decoration: InputDecoration(hintText: 'أعلى سعر'.tr))),
                ]),
                Builder(builder: (_) {
                  final top = purpose == 'rent' ? 2000000.0 : 1000000000.0;
                  final cur = ((int.tryParse(mx.text.trim()) ?? 0).toDouble()).clamp(0.0, top);
                  return Slider(
                    value: cur == 0 ? top : cur,
                    max: top,
                    divisions: 100,
                    onChanged: (x) => set(() => mx.text = x >= top ? '' : '${(x / 10000).round() * 10000}'),
                  );
                }),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in (purpose == 'rent'
                          ? const {100000: 'أقصى 100 ألف', 200000: 'أقصى 200 ألف', 300000: 'أقصى 300 ألف', 500000: 'أقصى 500 ألف', 1000000: 'أقصى 1 مليون'}
                          : const {50000000: 'أقصى 50 مليون', 100000000: 'أقصى 100 مليون', 200000000: 'أقصى 200 مليون', 500000000: 'أقصى 500 مليون'})
                      .entries)
                    pill(e.value, mx.text == '${e.key}', () => set(() => mx.text = mx.text == '${e.key}' ? '' : '${e.key}')),
                ]),
                label('المساحة (أقل شي)'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final n in const [0, 100, 150, 200, 300, 500]) pill(n == 0 ? 'أي مساحة' : '$n م²', sz == n, () => set(() => sz = n)),
                ]),
                label('الناشر'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in {'': 'الكل', ...kPublisher}.entries) pill(e.value, pt == e.key, () => set(() => pt = e.key)),
                ]),
                if (purpose == 'sale') ...[
                  label('نوع السند'),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final e in {'': 'الكل', ...kDeed}.entries) pill(e.value, sd == e.key, () => set(() => sd = e.key)),
                  ]),
                ],
                label('فاتورة الماء'),
                seg({'': 'الكل', ...kUtil}, wa, (v) => set(() => wa = v)),
                label('فاتورة الكهرباء'),
                seg({'': 'الكل', ...kUtil}, el, (v) => set(() => el = v)),
                label('المنطقة'),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () async {
                    final v = await pickArea(c, city, purpose: purpose);
                    if (v != null) set(() => city = v);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.location_on_outlined), suffixIcon: Icon(Icons.keyboard_arrow_down)),
                    child: Text(city.isEmpty ? 'كل المناطق'.tr : city, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ),
              ]),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
                child: Row(children: [
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 54,
                      child: FilledButton.tonal(
                        onPressed: () {
                          mn.clear();
                          mx.clear();
                          set(() {
                            type = '';
                            sz = 0;
                            pt = wa = el = sd = city = '';
                          });
                        },
                        child: Text('مسح الكل'.tr, style: const TextStyle(fontSize: 17)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: Text('${'عرض النتائج'.tr} (${count()})', style: const TextStyle(fontSize: 17)),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    setState(() {
      _minP = int.tryParse(mn.text.trim()) ?? 0;
      _maxP = int.tryParse(mx.text.trim()) ?? 0;
      _purpose = purpose;
      _type = type;
      _minSz = sz;
      _pt = pt;
      _fWa = wa;
      _fEl = el;
      _sd = sd;
      _city = city;
    });
  }

  int _count(List<Prop> all, String t) => all.where((p) => p.visible && p.purpose == _purpose && p.type == t && _place(p)).length;

  void _push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  Future<void> _pickGov() async {
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => ListView(
        children: [
          ListTile(title: Text('كل المحافظات'.tr), onTap: () => Navigator.pop(c, '')),
          for (final g in kGovs.keys) ListTile(title: Text(g.tr), selected: g == _gov, onTap: () => Navigator.pop(c, g)),
        ],
      ),
    );
    if (v != null)
      setState(() {
        _gov = v;
        _city = '';
      });
  }

  Future<void> _pickArea() async {
    final v = await pickArea(context, _city, purpose: _purpose);
    if (v != null) setState(() => _city = v);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Listings.instance, Favs.instance, Social.instance]),
      builder: (context, _) {
        final l = Listings.instance;
        final list = _filtered(l.all);
        final dark = Theme.of(context).brightness == Brightness.dark;
        final card = dark ? const Color(0xFF1C1C1C) : Colors.white;
        final muted = dark ? const Color(0xFF9DA7B8) : const Color(0xFF5C636E);
        final pins = l.all.where((p) => p.visible && p.pinned && _place(p)).toList();
        final name = '${Social.instance.me['name'] ?? ''}'.split(' ').first;
        final types = _typesByPurpose[_purpose]!;
        return RefreshIndicator(
          onRefresh: () {
            Fx.tap();
            return l.load();
          },
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                toolbarHeight: 56,
                backgroundColor: dark ? const Color(0xFF161616) : Colors.white,
                surfaceTintColor: Colors.transparent,
                shape: Border(bottom: BorderSide(color: dark ? const Color(0xFF2A2A2A) : const Color(0xFFE6E4DE))),
                titleSpacing: 12,
                title: Row(
                  children: [
                    ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/icon.png', width: 28, height: 28)),
                    const SizedBox(width: 7),
                    Text(
                      (widget.favsOnly ? 'المفضلة' : 'أجرلي').tr,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: dark ? kYellow : const Color(0xFF7A6200)),
                    ),
                  ],
                ),
                actions: [
                  if (Api.signedIn)
                    IconButton.outlined(
                      style: IconButton.styleFrom(side: BorderSide(color: dark ? const Color(0xFF333333) : const Color(0xFFE2E2E2)), backgroundColor: card),
                      onPressed: () => _push(const NotifsScreen()),
                      icon: const Icon(Icons.notifications_none, size: 22),
                    ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 10),
                    child: IconButton.outlined(
                      style: IconButton.styleFrom(
                        side: BorderSide(color: dark ? const Color(0xFF333333) : const Color(0xFFE2E2E2)),
                        backgroundColor: card,
                      ),
                      onPressed: () => themeMode.value = dark ? ThemeMode.light : ThemeMode.dark,
                      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 22),
                    ),
                  ),
                ],
              ),
              if (!widget.favsOnly) ...[
                SliverToBoxAdapter(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                    decoration: const BoxDecoration(
                      color: kYellow,
                      borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(() {
                          final h = DateTime.now().hour;
                          final g = (h >= 4 && h < 12 ? 'صباح الخير' : h < 17 ? 'هلا بيك' : 'مساء الخير').tr;
                          final e = h >= 4 && h < 12 ? '☀️' : h < 17 ? '👋' : '🌙';
                          return name.isEmpty ? '$g $e' : '$g $name $e';
                        }(), style: const TextStyle(fontSize: 13, color: Color(0xFF3A3200))),
                        const SizedBox(height: 14),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          children: [
                            InkWell(
                              onTap: _pickGov,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.location_on_outlined, size: 18, color: Color(0xFF121212)),
                                  const SizedBox(width: 5),
                                  Text(
                                    (_gov.isEmpty ? 'كل المحافظات' : _gov).tr,
                                    style: Theme.of(context).textTheme.titleLarge
                                        ?.copyWith(fontSize: 17, fontWeight: FontWeight.w700, color: const Color(0xFF121212)),
                                  ),
                                  const Icon(Icons.keyboard_arrow_down, size: 18, color: Color(0xFF121212)),
                                ],
                              ),
                            ),
                            if (_gov == 'كركوك')
                              InkWell(
                                onTap: _pickArea,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(color: const Color(0x73FFFFFF), borderRadius: BorderRadius.circular(8)),
                                  child: Text(
                                    '${_city.isEmpty ? 'كل المناطق' : _city} ⌄',
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF121212)),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 52,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                                child: Row(
                                  children: [
                                    const Icon(Icons.search, color: Color(0xFF6B6B6B)),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: TextField(
                                        style: const TextStyle(fontSize: 15, color: Color(0xFF121212)),
                                        decoration: InputDecoration(
                                          hintText: 'دوّر على منطقة أو نوع عقار'.tr,
                                          hintStyle: TextStyle(color: Color(0xFF8A8A8A)),
                                          filled: false,
                                          border: InputBorder.none,
                                          isCollapsed: true,
                                        ),
                                        onChanged: (v) => setState(() => _q = v.trim()),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            InkWell(
                              onTap: _filters,
                              child: Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(color: const Color(0xFF121212), borderRadius: BorderRadius.circular(16)),
                                child: const Icon(Icons.filter_list, color: kYellow),
                              ),
                            ),
                          ],
                        ),
                        if (Api.signedIn && (_type.isNotEmpty || _gov.isNotEmpty || _city.isNotEmpty || _minP > 0 || _maxP > 0 || _minSz > 0 || _pt.isNotEmpty || _fWa.isNotEmpty || _fEl.isNotEmpty)) ...[
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: kBlack, foregroundColor: kYellow, shape: const StadiumBorder()),
                              onPressed: _saveSearch,
                              icon: const Icon(Icons.notifications_none),
                              label: Text('نبّهني بإعلانات مثل هذي'.tr, style: const TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SliverToBoxAdapter(
                  child: Padding(padding: EdgeInsets.only(top: 12), child: StoryRow()),
                ),
                SliverToBoxAdapter(child: _renew()),
                if (!widget.favsOnly)
                  SliverToBoxAdapter(
                    child: ListenableBuilder(
                      listenable: Recent.instance,
                      builder: (_, __) => MiniStrip('شاهدتها مؤخراً', [
                        for (final id in Recent.instance.ids)
                          if (l.all.where((p) => p.id == id && p.visible).firstOrNull case final p?) p,
                      ]),
                    ),
                  ),
                if (!widget.favsOnly)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => WebPage(path: 'about.html', title: 'حول أجرلي'.tr),
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            gradient: const SweepGradient(
                              colors: [Color(0xFF22D3EE), Color(0xFF8B5CF6), Color(0xFFEC4899), Color(0xFFF59E0B), Color(0xFF84CC16), Color(0xFF22D3EE)],
                            ),
                          ),
                          child: Container(
                            height: 150,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFF2A2A2A), Color(0xFF0E0E0E)],
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(999)),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.info_outline, size: 16, color: Colors.white),
                                      const SizedBox(width: 5),
                                      Text(
                                        'حول أجرلي'.tr,
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                      ),
                                    ],
                                  ),
                                ),
                                const Spacer(),
                                Image.asset('assets/logo.png', height: 40, color: kYellow),
                                Text('عقارات · سيارات · خدمات · وظائف'.tr, style: const TextStyle(color: Colors.white, fontSize: 14)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  sliver: SliverList.list(
                    children: [
                      // rent / sale
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(16)),
                        child: Row(
                          children: [
                            for (final m in const [
                              ['rent', 'للإيجار'],
                              ['sale', 'للبيع'],
                            ])
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    _purpose = m[0];
                                    _type = '';
                                  }),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    height: 44,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: _purpose == m[0] ? const Color(0xFF121212) : Colors.transparent,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      m[1].tr,
                                      style: GoogleFonts.notoKufiArabic(fontSize: 16, fontWeight: FontWeight.w800, color: _purpose == m[0] ? kYellow : muted),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (final t in types.take(2)) ...[Expanded(child: _bigTile(t, _count(l.all, t))), if (t == types.first) const SizedBox(width: 12)],
                        ],
                      ),
                      const SizedBox(height: 10),
                      GridView.count(
                        crossAxisCount: 3,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.2,
                        padding: EdgeInsets.zero,
                        children: [for (final t in types.skip(2)) _smallTile(t, _count(l.all, t))],
                      ),
                      _services(),
                      if (!widget.favsOnly) _projects(),
                      if (pins.isNotEmpty) ...[
                        _heading('إعلانات مميزة'),
                        SizedBox(
                          height: 196,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: pins.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 12),
                            itemBuilder: (_, i) => _featured(pins[i], card, muted),
                          ),
                        ),
                      ],
                      _heading(
                        _type.isEmpty
                            ? (_purpose == 'rent' ? 'عقارات للإيجار' : 'عقارات للبيع')
                            : '${_plural[_type]!.tr} ${(_purpose == 'rent' ? 'للإيجار' : 'للبيع').tr}',
                        trailing: '${list.length}',
                      ),
                    ],
                  ),
                ),
              ],
              if (l.loading && l.all.isEmpty)
                SliverList.builder(itemCount: 3, itemBuilder: (_, __) => const CardSkeleton())
              else if (l.error != null && l.all.isEmpty)
                SliverFillRemaining(child: Center(child: Text(l.error!)))
              else if (list.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(40),
                    child: Center(child: Text(widget.favsOnly ? 'ما حفظت أي إعلان بعد. اضغط ♡ على أي إعلان' : 'ماكو إعلانات بهذا البحث')),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 100),
                  sliver: SliverList.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 14),
                    itemBuilder: (_, i) => PropCard(list[i]),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _heading(String t, {String? trailing}) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 28, 2, 12),
    child: Row(
      children: [
        Expanded(
          child: Text(t.tr, style: GoogleFonts.notoKufiArabic(fontSize: 19, fontWeight: FontWeight.w700)),
        ),
        if (trailing != null) Text(trailing, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
      ],
    ),
  );

  Widget _bigTile(String t, int n) {
    final sel = _type == t;
    return GestureDetector(
      onTap: () => setState(() => _type = sel ? '' : t),
      child: Container(
        height: 128,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: grad(_tileColors[t]!),
          borderRadius: BorderRadius.circular(16),
          border: sel ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3) : null,
          boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 14, offset: Offset(0, 6))],
        ),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _plural[t]!.tr,
                  style: GoogleFonts.notoKufiArabic(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                ),
                Text(n == 0 ? 'كن أول من ينشر'.tr : '$n ${'إعلان'.tr}', style: const TextStyle(fontSize: 13, color: Color(0xBFFFFFFF))),
              ],
            ),
            PositionedDirectional(
              end: -6,
              bottom: -12,
              child: CustomPaint(
                size: const Size(84, 70),
                painter: _HousePainter(t == 'apt' ? const Color(0xFF3E1C70) : const Color(0xFF7A2E05), t == 'apt' ? kYellow : const Color(0xFFFFE3C2)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _smallTile(String t, int n) {
    final sel = _type == t;
    return GestureDetector(
      onTap: () => setState(() => _type = sel ? '' : t),
      child: Container(
        decoration: BoxDecoration(
          gradient: grad(_tileColors[t]!),
          borderRadius: BorderRadius.circular(16),
          border: sel ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 3) : null,
          boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 14, offset: Offset(0, 6))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(12)),
              child: Icon(_tileIcons[t], color: Colors.white, size: 22),
            ),
            const SizedBox(height: 4),
            Text(
              _plural[t]!.tr,
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
            ),
            Text(
              n == 0 ? '+ ${'أضف'.tr}' : '$n',
              style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  static List<Map<String, dynamic>>? _proj;
  static String _cs = '';

  Future<void> _loadProj() async {
    try {
      final r = await sb.from('settings').select('data').eq('id', 'main').maybeSingle();
      final d = Map<String, dynamic>.from((r?['data'] as Map?) ?? {});
      _cs = '${d['csPhone'] ?? d['contact'] ?? ''}';
      final l = [
        for (final x in (d['projects'] as List? ?? const []))
          if (x is Map && x['on'] != 0) Map<String, dynamic>.from(x),
      ]..sort((a, b) => ((b['ts'] as num?) ?? 0).compareTo((a['ts'] as num?) ?? 0));
      if (mounted) setState(() => _proj = l);
    } catch (_) {
      _proj = [];
    }
  }

  String _wa(String p) => p.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp('^0'), '964');

  static List<Map<String, dynamic>>? _exp;

  Future<void> _loadExp() async {
    _exp = [];
    try {
      final ph = Api.myPhone, d = DateTime.now().millisecondsSinceEpoch;
      final r = await Future.wait([sb.rpc('market_by', params: {'p_u': ph}), sb.rpc('cars_by', params: {'p_u': ph})]);
      final l = <Map<String, dynamic>>[];
      for (var k = 0; k < 2; k++) {
        for (final x in (r[k] as List? ?? const [])) {
          final m = Map<String, dynamic>.from(x as Map), ex = (m['ex'] as num?)?.toInt() ?? 0;
          if (m['st'] == 'a' && ex > d && ex - d < 172800000) l.add(m);
        }
      }
      if (mounted) setState(() => _exp = l);
    } catch (_) {}
  }

  Widget _renew() {
    if (widget.favsOnly || !Api.signedIn) return const SizedBox.shrink();
    if (_exp == null) {
      _loadExp();
      return const SizedBox.shrink();
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final d = DateTime.now().millisecondsSinceEpoch;
    return Column(children: [
      for (final x in _exp!)
        Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF1C1C1C) : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA)),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${x['t'] ?? [x['mk'], x['md'], x['yr']].where((e) => e != null).join(' ')}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.notoKufiArabic(fontSize: 18, fontWeight: FontWeight.w800)),
                Text('${'ينتهي إعلانك بعد'.tr} ${(((x['ex'] as num) - d) / 86400000).ceil().clamp(1, 99)} ${'يوم'.tr}',
                    style: TextStyle(color: Theme.of(context).hintColor, fontSize: 15)),
              ]),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(110, 52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              onPressed: () => _push(WebPage(path: '', title: 'جدّد'.tr)),
              child: Text('جدّد'.tr, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
    ]);
  }

  Widget _projects() {
    if (_proj == null) {
      _loadProj();
      return const SizedBox.shrink();
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    const st = {'c': 'قيد الإنشاء', 'r': 'جاهز للتسليم', 's': 'قريباً'};
    final head = Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Text('🏗️ ${'مشاريع جديدة في كركوك'.tr}', style: GoogleFonts.notoKufiArabic(fontSize: 18, fontWeight: FontWeight.w800)),
    );
    if (_proj!.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          head,
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => launchUrl(Uri.parse('https://wa.me/${_wa(_cs)}'), mode: LaunchMode.externalApplication),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF1C1C1C) : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: kYellow, width: 1.5),
              ),
              child: Row(
                children: [
                  const Text('🏗️', style: TextStyle(fontSize: 30)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('هل أنت مطوّر عقاري؟'.tr, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        Text('اعرض مشروعك هنا لآلاف الباحثين بكركوك'.tr, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                      ],
                    ),
                  ),
                  Text(
                    '${'تواصل معنا'.tr} ←',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFD9A100)),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        head,
        SizedBox(
          height: 180,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _proj!.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final x = _proj![i], ph = (x['ph'] as List?)?.cast<dynamic>() ?? const [];
              return InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  final w = '${x['w'] ?? ''}'.trim(), t = _wa('${x['t'] ?? ''}');
                  if (w.startsWith('https://')) {
                    launchUrl(Uri.parse(w), mode: LaunchMode.externalApplication);
                  } else if (t.isNotEmpty) {
                    launchUrl(
                      Uri.parse('https://wa.me/$t?text=${Uri.encodeComponent('هلا، أسأل عن مشروع ${x['n']} بتطبيق أجرلي')}'),
                      mode: LaunchMode.externalApplication,
                    );
                  }
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    width: 240,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ph.isEmpty ? Container(color: const Color(0xFF2C2C2C)) : Img('${ph.first}'),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xCC000000)]),
                          ),
                        ),
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(999)),
                            child: Text(
                              (st[x['s']] ?? 'مشروع').tr,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF121212)),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 12,
                          right: 12,
                          left: 12,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${x['n'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.notoKufiArabic(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                              ),
                              Text('📍 ${x['a'] ?? 'كركوك'}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _services() {
    final items = <(String, List<int>, IconData, VoidCallback)>[
      ('طلبات سكن', [0xFFFF6B6B, 0xFFD92D20], Icons.search, () => _push(const WantsScreen())),
      ('سوق الجمعة', [0xFFB26BFF, 0xFF6A2FD6], Icons.shopping_bag_outlined, () => _push(const ItemsScreen(kind: 'm'))),
      ('سيارتي', [0xFFFF8A3D, 0xFFD9480F], Icons.directions_car_outlined, () => _push(const ItemsScreen(kind: 'c'))),
      ('وظّفني', [0xFF8B5CF6, 0xFF5B21B6], Icons.work_outline, () => _push(const ItemsScreen(kind: 'j'))),
      ('صيانة ونقل', [0xFF2EC4C4, 0xFF14858F], Icons.build_outlined, () => _push(const ServicesScreen())),
      ('منزلي', [0xFF22B07D, 0xFF0E7A55], Icons.home_outlined, () => _push(const SectionsScreen())),
    ];
    return Container(
      margin: const EdgeInsets.only(top: 28),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [kYellow, Color(0xFFFFC933)]),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFC99700), width: 1.5),
        boxShadow: const [BoxShadow(color: Color(0x40F5B800), blurRadius: 28, offset: Offset(0, 10))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
            child: Text(
              'خدمات أجرلي'.tr,
              style: GoogleFonts.notoKufiArabic(fontSize: 17, fontWeight: FontWeight.w800, color: const Color(0xFF1D1D1D)),
            ),
          ),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.3,
            padding: EdgeInsets.zero,
            children: [
              for (final it in items)
                GestureDetector(
                  onTap: it.$4,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: grad(it.$2),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6))],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0x2EFFFFFF),
                            border: Border.all(color: const Color(0x59FFFFFF), width: 1.5),
                          ),
                          child: Icon(it.$3, color: Colors.white, size: 18),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          it.$1.tr,
                          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _featured(Prop p, Color card, Color muted) => GestureDetector(
    onTap: () => _push(DetailScreen(p)),
    child: Container(
      width: 196,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 116,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(color: const Color(0xFFD9D2BF), child: Img(p.thumb)),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      'مميز'.tr,
                      style: TextStyle(color: Color(0xFF121212), fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(money(p.price), style: GoogleFonts.notoKufiArabic(fontSize: 15, fontWeight: FontWeight.w800)),
                Text(
                  '${kTypeNames[p.type] ?? ''} · ${p.city.isEmpty ? p.gov : p.city}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _HousePainter extends CustomPainter {
  final Color fg, wall;
  _HousePainter(this.fg, this.wall);
  @override
  void paint(Canvas c, Size s) {
    final k = s.width / 96;
    c.scale(k, k);
    c.drawRRect(RRect.fromLTRBR(14, 34, 76, 76, const Radius.circular(4)), Paint()..color = wall);
    c.drawPath(
      Path()
        ..moveTo(6, 40)
        ..lineTo(45, 8)
        ..lineTo(84, 40),
      Paint()
        ..color = fg
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeJoin = StrokeJoin.round,
    );
    c.drawRRect(RRect.fromLTRBR(38, 50, 54, 76, const Radius.circular(2)), Paint()..color = fg);
  }

  @override
  bool shouldRepaint(_) => false;
}


/// The area picker like the site's: a search box, Kirkuk city / districts tabs and a two-column grid with listing counts.
Future<String?> pickArea(BuildContext context, String cur, {String purpose = ''}) {
  var tab = kQada.values.any((l) => l.contains(cur)) ? 1 : 0;
  var q = '';
  final counts = <String, int>{};
  for (final p in Listings.instance.all) {
    if (p.visible && (purpose.isEmpty || p.purpose == purpose)) counts[p.city] = (counts[p.city] ?? 0) + 1;
  }
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(builder: (c, set) {
      final dark = Theme.of(c).brightness == Brightness.dark;
      Widget cell(String n, {bool all = false}) {
        final on = all ? cur.isEmpty : cur == n;
        final k = counts[n] ?? 0;
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.pop(c, all ? '' : n),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: on ? kYellow.withValues(alpha: .15) : (dark ? const Color(0xFF1C1C1C) : Colors.white),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: on ? kYellow : (dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA)), width: on ? 2 : 1),
            ),
            child: Row(children: [
              Expanded(child: Text(all ? 'كل المناطق'.tr : n, style: const TextStyle(fontWeight: FontWeight.w700))),
              if (on) const Icon(Icons.check_circle, color: kYellow, size: 20) else if (k > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: Theme.of(c).dividerColor.withValues(alpha: .3), borderRadius: BorderRadius.circular(99)),
                  child: Text('$k', style: const TextStyle(fontSize: 12)),
                ),
            ]),
          ),
        );
      }

      Widget grid(List<String> l) => GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 3.4,
            children: [for (final n in l) if (q.isEmpty || n.contains(q)) cell(n)],
          );
      final city = [for (final a in kAreas) a[0] as String];
      return SizedBox(
        height: MediaQuery.of(c).size.height * .85,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(child: Text('المنطقة'.tr, style: GoogleFonts.notoKufiArabic(fontSize: 22, fontWeight: FontWeight.w800))),
              IconButton.filledTonal(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(onChanged: (v) => set(() => q = v.trim()), decoration: InputDecoration(hintText: 'ابحث...'.tr, prefixIcon: const Icon(Icons.search))),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(selectedBackgroundColor: kYellow, selectedForegroundColor: kBlack),
              segments: [ButtonSegment(value: 0, label: Text('مدينة كركوك'.tr)), ButtonSegment(value: 1, label: Text('الأقضية والنواحي'.tr))],
              selected: {tab},
              onSelectionChanged: (x) => set(() => tab = x.first),
            ),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (q.isEmpty) ...[cell('', all: true), const SizedBox(height: 12)],
              if (tab == 0) ...[
                Text('مدينة كركوك'.tr, style: TextStyle(color: Theme.of(c).hintColor)),
                const SizedBox(height: 8),
                grid(city),
              ] else
                for (final e in kQada.entries) ...[
                  Padding(padding: const EdgeInsets.only(top: 6, bottom: 8), child: Text(e.key.tr, style: TextStyle(color: Theme.of(c).hintColor))),
                  grid(e.value),
                ],
            ]),
          ),
        ]),
      );
    }),
  );
}
