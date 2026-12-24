import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import '../core/i18n.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/models.dart';
import '../core/recent.dart';
import '../core/api.dart';
import '../core/social.dart';
import '../core/theme.dart';
import 'social_screens.dart';
import 'widgets.dart';
import 'home.dart' show Listings;

class DetailScreen extends StatefulWidget {
  final Prop p;
  const DetailScreen(this.p, {super.key});
  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  final _sc = ScrollController();
  int _page = 0;
  List<Map<String, dynamic>> _rt = [];
  int _stars = 5;
  final _note = TextEditingController();

  Object get _pid => int.tryParse(widget.p.id) ?? widget.p.id;

  @override
  void initState() {
    super.initState();
    _loadRatings();
    Recent.instance.add(widget.p.id);
  }

  Future<void> _loadRatings() async {
    try {
      final r = await sb.from('ratings').select('data').eq('data->>pid', widget.p.id);
      if (mounted) setState(() => _rt = [for (final x in r) Map<String, dynamic>.from(x['data'] as Map)]);
    } catch (_) {}
  }

  void _msg(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m.tr)));

  Future<void> _rate() async {
    if (!Api.signedIn) return _msg('سجّل دخولك أولاً');
    final me = Api.myPhone;
    final d = {'pid': _pid, 'u': me, 's': _stars, 't': _note.text.trim()};
    try {
      await sb.from('ratings').upsert({'id': '${widget.p.id}|$me', 'data': d});
      _note.clear();
      _msg('تم إرسال التقييم');
      _loadRatings();
    } catch (_) {
      _msg('صار خطأ، حاول مرة ثانية');
    }
  }

  Widget _ratings() {
    final avg = _rt.isEmpty ? 0.0 : _rt.map((r) => (r['s'] as num?) ?? 0).reduce((a, b) => a + b) / _rt.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Icon(Icons.star_border),
        const SizedBox(width: 6),
        Text('التقييمات'.tr, style: GoogleFonts.notoKufiArabic(fontSize: 18, fontWeight: FontWeight.w800)),
        const Spacer(),
        if (_rt.isNotEmpty) Text('${avg.toStringAsFixed(1)} ★ (${_rt.length})', style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFD9A100))),
      ]),
      const SizedBox(height: 8),
      if (_rt.isEmpty) Text('لا تقييمات'.tr, style: TextStyle(color: Theme.of(context).hintColor)),
      for (final r in _rt.take(20))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('★' * ((r['s'] as num?)?.toInt() ?? 0), style: const TextStyle(color: Color(0xFFD9A100))),
            const SizedBox(width: 8),
            Expanded(child: Text('${Social.instance.nameOf('${r['u']}')}${(r['t'] ?? '').toString().isEmpty ? '' : ': ${r['t']}'}')),
          ]),
        ),
      if (Api.signedIn && widget.p.owner != Api.myPhone) ...[
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          initialValue: _stars,
          items: [for (var n = 5; n >= 1; n--) DropdownMenuItem(value: n, child: Text('★' * n))],
          onChanged: (v) => setState(() => _stars = v ?? 5),
        ),
        const SizedBox(height: 8),
        TextField(controller: _note, decoration: InputDecoration(hintText: 'تعليق'.tr)),
        const SizedBox(height: 8),
        FilledButton.tonal(onPressed: _rate, child: Text('إرسال التقييم'.tr)),
      ],
    ]);
  }

  bool get _private {
    final v = widget.p.raw['pv'];
    return (v == true || v == 1 || v == '1') && widget.p.owner != Api.myPhone;
  }

  static const _inc = ['أقل من 500 ألف', '500 – 750 ألف', '750 ألف – مليون', 'أكثر من مليون'];

  Future<void> _apply() async {
    if (!Api.signedIn) return _msg('سجّل دخولك حتى تقدّم طلب');
    final n = TextEditingController(text: Social.instance.name), f = TextEditingController(), j = TextEditingController(), ph = TextEditingController(text: Api.myPhone);
    var sal = 0;
    var agree = false;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('تقديم طلب'.tr, style: GoogleFonts.notoKufiArabic(fontSize: 18, fontWeight: FontWeight.w800)),
              Text('رقم المؤجر ما يظهر. طلبك يوصله هو، وبعدها يختار ويتواصل ويّاك.'.tr, style: TextStyle(color: Theme.of(c).hintColor)),
              const SizedBox(height: 10),
              TextField(controller: n, decoration: InputDecoration(labelText: 'الاسم'.tr)),
              const SizedBox(height: 8),
              TextField(controller: f, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'عدد أفراد العائلة'.tr)),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: sal,
                decoration: InputDecoration(labelText: 'الراتب الشهري'.tr),
                items: [for (var k = 0; k < _inc.length; k++) DropdownMenuItem(value: k, child: Text(_inc[k].tr))],
                onChanged: (v) => set(() => sal = v ?? 0),
              ),
              const SizedBox(height: 8),
              TextField(controller: j, decoration: InputDecoration(labelText: 'مكان العمل'.tr, hintText: 'مثال: معلم - مديرية تربية كركوك'.tr)),
              const SizedBox(height: 8),
              TextField(controller: ph, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: 'رقم الموبايل'.tr)),
              CheckboxListTile(value: agree, onChanged: (v) => set(() => agree = v ?? false), title: Text('أوافق أن تُعرض بياناتي للمؤجر'.tr), contentPadding: EdgeInsets.zero),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('إرسال الطلب'.tr)),
            ]),
          ),
        ),
      ),
    );
    if (ok != true) return;
    final fam = int.tryParse(f.text.trim()) ?? 0;
    if (n.text.trim().isEmpty || fam < 1 || j.text.trim().isEmpty || !RegExp(r'^07\d{9}$').hasMatch(ph.text.trim())) return _msg('أكمل كل الحقول بشكل صحيح');
    if (!agree) return _msg('لازم توافق على عرض بياناتك للمؤجر');
    final id = '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${Api.myPhone.hashCode.toRadixString(36)}';
    try {
      await sb.from('apps').insert({
        'id': id,
        'data': {
          'id': id, 'pid': _pid, 'u': Api.myPhone, 'lo': widget.p.owner, 'name': n.text.trim(), 'fam': fam, 'sal': sal,
          'job': j.text.trim(), 'ph': ph.text.trim(), 'st': 'new', 'ts': DateTime.now().millisecondsSinceEpoch,
        },
      });
      _msg('وصل طلبك للمؤجر');
    } catch (_) {
      _msg('صار خطأ، حاول مرة ثانية');
    }
  }

  static const _reasons = ['إعلان وهمي أو نصب', 'معلومات أو سعر غلط', 'العقار مو متوفر', 'صور أو محتوى مسيء', 'غير ذلك'];

  Future<void> _report() async {
    if (!Api.signedIn) return _msg('سجّل دخولك أولاً');
    var i = 0;
    final note = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('إبلاغ عن إعلان'.tr, style: GoogleFonts.notoKufiArabic(fontSize: 18, fontWeight: FontWeight.w800)),
            Text(widget.p.title, style: TextStyle(color: Theme.of(c).hintColor)),
            for (var k = 0; k < _reasons.length; k++)
              RadioListTile<int>(value: k, groupValue: i, onChanged: (v) => set(() => i = v ?? 0), title: Text(_reasons[k].tr), contentPadding: EdgeInsets.zero),
            TextField(controller: note, maxLines: 2, decoration: InputDecoration(hintText: 'تفاصيل (اختياري)'.tr)),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: () => Navigator.pop(c, true), icon: const Icon(Icons.outlined_flag), label: Text('إرسال البلاغ'.tr)),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    final id = '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${widget.p.id.hashCode.toRadixString(36)}';
    final t = note.text.trim();
    try {
      await sb.from('reports').insert({
        'id': id,
        'data': {
          'id': id, 'pid': _pid, 'title': widget.p.title, 'owner': widget.p.owner, 'by': Api.myPhone,
          'r': _reasons[i], 't': t.length > 300 ? t.substring(0, 300) : t, 'st': 'new', 'ts': DateTime.now().millisecondsSinceEpoch,
        },
      });
      _msg('وصل بلاغك لخدمة العملاء، شكراً');
    } catch (_) {
      _msg('صار خطأ، حاول مرة ثانية');
    }
  }

  Future<void> _go(Uri u) async {
    if (!await launchUrl(u, mode: LaunchMode.externalApplication) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ما تكدر تفتح هذا الرابط على هذا الجهاز'.tr)));
    }
  }

  String get _intl => widget.p.phone.startsWith('0') ? '964${widget.p.phone.substring(1)}' : widget.p.phone;

  Widget _box(Widget child) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _dark ? const Color(0xFF1C1C1C) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA)),
        ),
        child: child,
      );

  bool get _dark => Theme.of(context).brightness == Brightness.dark;

  Widget _round(IconData i, VoidCallback onTap) => Material(
        color: const Color(0xCC121212),
        shape: const CircleBorder(),
        child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox.square(dimension: 52, child: Icon(i, color: Colors.white, size: 22))),
      );

  Widget _fact(IconData icon, String label, String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: _dark ? const Color(0xFF242424) : const Color(0xFFF2F3F5), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(icon, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label.tr, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
              Text(value.tr, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.p, ph = p.photos.isEmpty ? [p.thumb] : p.photos;
    final hasLoc = p.lat != null && p.lng != null && p.lat != 0;
    final facts = <(IconData, String, String)>[
      if (p.size.isNotEmpty && p.size != '0') (Icons.straighten, 'المساحة', '${p.size} م²'),
      (Icons.sell_outlined, 'النوع', p.typeLabel),
      if (p.rooms.isNotEmpty && p.rooms != '0') (Icons.bed_outlined, 'الغرف', p.rooms),
      if (p.baths.isNotEmpty && p.baths != '0') (Icons.bathtub_outlined, 'الحمامات', p.baths),
      if (p.floor.isNotEmpty) (Icons.layers_outlined, 'الطابق', p.floor),
      if (p.water.isNotEmpty) (Icons.water_drop_outlined, 'فاتورة الماء', p.water),
      if (p.power.isNotEmpty) (Icons.bolt_outlined, 'فاتورة الكهرباء', p.power),
      if (p.deed.isNotEmpty) (Icons.description_outlined, 'السند', p.deed),
    ];
    final share = () => shareCard(context, p);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 52,
        titleSpacing: 0,
        title: Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/icon.png', width: 28, height: 28)),
          const SizedBox(width: 7),
          Text('أجرلي'.tr, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _dark ? kYellow : const Color(0xFF7A6200))),
        ]),
      ),
      body: ListView(controller: _sc, padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        _box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Stack(fit: StackFit.expand, children: [
                PageView.builder(
                  itemCount: ph.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (_, i) => AnimatedBuilder(
                    animation: _sc,
                    builder: (_, child) {
                      final y = _sc.hasClients ? _sc.offset : 0.0;
                      // pull down: grows; scroll up: drifts slower than the page
                      return Transform.translate(offset: Offset(0, y > 0 ? y * .35 : 0), child: Transform.scale(scale: y < 0 ? 1 - y / 300 : 1 + y / 1200, child: child));
                    },
                    child: i == 0 ? Hero(tag: 'p${p.id}', child: Img(ph[0])) : Img(ph[i]),
                  ),
                ),
                Positioned(top: 12, left: 12, child: Row(children: [_round(Icons.share_outlined, share), const SizedBox(width: 8), FavButton(p.id)])),
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 10)]),
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: money(p.price), style: GoogleFonts.notoKufiArabic(fontSize: 18, fontWeight: FontWeight.w800, color: const Color(0xFF121212))),
                      TextSpan(text: p.isRent ? ' / شهرياً' : '', style: const TextStyle(fontSize: 13, color: Color(0xFF121212))),
                    ])),
                  ),
                ),
                if (ph.length > 1)
                  Positioned(
                    bottom: 18,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0x99121212), borderRadius: BorderRadius.circular(20)),
                      child: Text('${_page + 1}/${ph.length}', style: const TextStyle(color: Colors.white, fontSize: 13)),
                    ),
                  ),
              ]),
            ),
          ),
          if (p.negotiable)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text('قابل للتفاوض'.tr, style: TextStyle(color: Theme.of(context).hintColor))),
          const SizedBox(height: 14),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: const Color(0xFF121212), borderRadius: BorderRadius.circular(12), border: Border.all(color: kYellow, width: 1.5)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.location_on_outlined, size: 16, color: kYellow),
                const SizedBox(width: 4),
                Text(p.city.isEmpty ? p.gov : p.city, style: const TextStyle(color: kYellow, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          Text(p.title, style: GoogleFonts.notoKufiArabic(fontSize: 21, fontWeight: FontWeight.w800)),
          if (p.publisher.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: const Color(0x1A2266D6), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFF2266D6))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.layers_outlined, size: 15, color: Color(0xFF2266D6)),
                  const SizedBox(width: 4),
                  Text(p.publisher, style: const TextStyle(color: Color(0xFF2266D6), fontWeight: FontWeight.w700, fontSize: 13)),
                ]),
              ),
            ),
          ],
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.5,
            padding: EdgeInsets.zero,
            children: [for (final f in facts) _fact(f.$1, f.$2, f.$3)],
          ),
          if (p.desc.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('الوصف'.tr, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 6),
            SelectableText(p.desc, style: const TextStyle(fontSize: 15, height: 1.7)),
          ],
        ])),
        if (hasLoc)
          _box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(Icons.location_on_outlined, color: _dark ? kYellow : const Color(0xFF7A6200)),
              const SizedBox(width: 6),
              Text('الموقع'.tr, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: _dark ? kYellow : const Color(0xFF7A6200))),
            ]),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 200,
                child: FlutterMap(
                  options: MapOptions(initialCenter: LatLng(p.lat!, p.lng!), initialZoom: 15, interactionOptions: const InteractionOptions(flags: InteractiveFlag.none)),
                  children: [
                    TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'iq.ejari.app'),
                    MarkerLayer(markers: [Marker(point: LatLng(p.lat!, p.lng!), width: 40, height: 40, child: const Icon(Icons.location_pin, color: Colors.redAccent, size: 40))]),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: _greyBtn(Icons.location_on_outlined, 'خرائط Google', () => _go(Uri.parse('https://www.google.com/maps/search/?api=1&query=${p.lat},${p.lng}'))),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _greyBtn(Icons.explore_outlined, 'المسار', () => _go(Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${p.lat},${p.lng}'))),
              ),
            ]),
          ])),
        if (p.owner.isNotEmpty)
          _box(InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProfileScreen(phone: p.owner))),
            child: Row(children: [
              Avatar(Social.instance.photoOf(p.owner)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(Social.instance.nameOf(p.owner), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  Text(p.publisher.isEmpty ? 'المعلن' : p.publisher, style: TextStyle(color: Theme.of(context).hintColor)),
                ]),
              ),
              const Icon(Icons.chevron_left),
            ]),
          )),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: _dark ? const Color(0xFF2A2418) : const Color(0xFFF7EEDD), borderRadius: BorderRadius.circular(16)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.lock_outline, size: 18, color: Color(0xFFD9A100)),
            SizedBox(width: 8),
            Expanded(child: Text('نصيحة أمان: عاين العقار بنفسك قبل أي دفع، وتأكد من السند وهوية المالك. إذا أحد طلب عربون قبل المعاينة بلّغنا.'.tr, style: TextStyle(fontSize: 13, height: 1.6))),
          ]),
        ),
        const SizedBox(height: 16),
        _box(_ratings()),
        if (p.owner != Api.myPhone)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFFF7A7A), minimumSize: const Size.fromHeight(50)),
            icon: const Icon(Icons.outlined_flag),
            label: Text('إبلاغ عن الإعلان'.tr),
            onPressed: _report,
          ),
        MiniStrip('عقارات مشابهة', () {
              final l = Listings.instance.all.where((x) => x.visible && x.id != p.id && x.type == p.type && x.isRent == p.isRent && x.gov == p.gov).toList()
                ..sort((a, b) => ((a.price - p.price).abs()).compareTo((b.price - p.price).abs()));
              return l.take(10).toList();
            }()),
      ]),
      bottomNavigationBar: p.phone.isEmpty
          ? null
          : Container(
              decoration: BoxDecoration(
                color: _dark ? const Color(0xFF1C1C1C) : Colors.white,
                border: Border(top: BorderSide(color: _dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA))),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: _private
                      ? _gradBtn(Icons.person_outline, 'قدّم طلب (عائلة خاصة)', const [Color(0xFF25D366), Color(0xFF1EBE5A)], Colors.white, _apply)
                      : Row(children: [
                    Expanded(child: _gradBtn(Icons.call_outlined, 'اتصال', const [kYellow, Color(0xFFE0B000)], const Color(0xFF121212), () => _go(Uri.parse('tel:${p.phone}')))),
                    if (Api.signedIn && p.owner.isNotEmpty && p.owner != Api.myPhone) ...[
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 50,
                        height: 50,
                        child: _gradBtn(Icons.chat_bubble_outline, '', const [Color(0xFF121212), Color(0xFF2C2C2C)], kYellow,
                            () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(threadKey: '${p.id}|${Api.myPhone}', prop: p)))),
                      ),
                    ],
                    const SizedBox(width: 10),
                    Expanded(
                      child: _gradBtn(Icons.chat, 'واتساب', const [Color(0xFF25D366), Color(0xFF1EBE5A)], Colors.white,
                          () => _go(Uri.parse('https://wa.me/$_intl?text=${Uri.encodeComponent('مرحبا، بخصوص إعلانك على أجرلي: ${p.title}\nhttps://ejari.site/?p=${p.id}')}'))),
                    ),
                  ]),
                ),
              ),
            ),
    );
  }

  Widget _greyBtn(IconData i, String t, VoidCallback onTap) => Material(
        color: _dark ? const Color(0xFF2C2C2C) : const Color(0xFFE6E9ED),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            height: 50,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(i, size: 18), const SizedBox(width: 6), Text(t.tr, style: const TextStyle(fontSize: 16))]),
          ),
        ),
      );

  Widget _gradBtn(IconData i, String t, List<Color> c, Color fg, VoidCallback onTap) => Material(
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(gradient: LinearGradient(colors: c)),
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 50,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(i, color: fg, size: 20),
                if (t.isNotEmpty) ...[const SizedBox(width: 6), Text(t.tr, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 16))],
              ]),
            ),
          ),
        ),
      );
}


/// «بطاقة العقار»: a picture of the listing to share, plus the plain link.
Future<void> shareCard(BuildContext context, Prop p) async {
  final key = GlobalKey();
  final link = 'https://ejari.site/?p=${p.id}';
  Future<void> shot() async {
    try {
      final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await b.toImage(pixelRatio: 3);
      final d = await img.toByteData(format: ui.ImageByteFormat.png);
      await SharePlus.instance.share(ShareParams(text: '${p.title}\n$link', files: [XFile.fromData(d!.buffer.asUint8List(), mimeType: 'image/png', name: 'ajarli.png')]));
    } catch (_) {
      await SharePlus.instance.share(ShareParams(text: '${p.title}\n$link'));
    }
  }

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('بطاقة العقار'.tr, style: GoogleFonts.notoKufiArabic(fontSize: 20, fontWeight: FontWeight.w800))),
            IconButton.filledTonal(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)),
          ]),
          const SizedBox(height: 8),
          RepaintBoundary(
            key: key,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE4E2DA))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: Stack(fit: StackFit.expand, children: [
                      Img(p.thumb),
                      PositionedDirectional(
                        top: 8,
                        start: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(8)),
                          child: Text((p.isRent ? 'للإيجار' : 'للبيع').tr, style: const TextStyle(color: kBlack, fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 10),
                Text(p.title, style: const TextStyle(color: kBlack, fontSize: 18, fontWeight: FontWeight.w800)),
                Text('${p.city}، ${p.gov.isEmpty ? 'كركوك' : p.gov}', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                const SizedBox(height: 6),
                Text.rich(TextSpan(children: [
                  TextSpan(text: money(p.price), style: const TextStyle(color: kBlack, fontSize: 24, fontWeight: FontWeight.w900)),
                  if (p.isRent) TextSpan(text: ' / ${'شهرياً'.tr}', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                ])),
                if (p.size.isNotEmpty) Text('${p.size} م²', style: const TextStyle(color: Colors.black87, fontSize: 13)),
                const Divider(height: 20),
                Row(children: [
                  const Expanded(child: Text('ejari.site', style: TextStyle(color: Colors.black54, fontWeight: FontWeight.w700, fontSize: 12))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(8)),
                    child: Image.asset('assets/logo.png', height: 16),
                  ),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(height: 52, child: FilledButton(onPressed: shot, child: Text('مشاركة الصورة'.tr, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)))),
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: FilledButton.tonal(
              onPressed: () => SharePlus.instance.share(ShareParams(text: '${p.title}\n$link')),
              child: Text('مشاركة رابط الإعلان'.tr),
            ),
          ),
        ]),
      ),
    ),
  );
}
