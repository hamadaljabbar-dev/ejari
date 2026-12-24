import 'package:flutter/material.dart';
import '../core/i18n.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/models.dart';
import '../core/api.dart';
import '../core/social.dart';
import '../core/theme.dart';
import 'social_screens.dart';
import 'widgets.dart';

class DetailScreen extends StatefulWidget {
  final Prop p;
  const DetailScreen(this.p, {super.key});
  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  int _page = 0;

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
    final share = () => _go(Uri.parse('https://wa.me/?text=${Uri.encodeComponent('${p.title}\nhttps://ejari.site/?p=${p.id}')}'));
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
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        _box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Stack(fit: StackFit.expand, children: [
                PageView.builder(
                  itemCount: ph.length,
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (_, i) => i == 0 ? Hero(tag: 'p${p.id}', child: Img(ph[0])) : Img(ph[i]),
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
                  child: Row(children: [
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
