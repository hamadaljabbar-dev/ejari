import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/models.dart';
import '../core/api.dart';
import '../core/social.dart';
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ما تكدر تفتح هذا الرابط على هذا الجهاز')));
    }
  }

  String get _intl => widget.p.phone.startsWith('0') ? '964${widget.p.phone.substring(1)}' : widget.p.phone;

  @override
  Widget build(BuildContext context) {
    final p = widget.p, ph = p.photos, th = Theme.of(context);
    final facts = <List<String>>[
      ['النوع', p.typeLabel],
      ['المنطقة', [p.gov, p.city].where((e) => e.isNotEmpty).join(' · ')],
      if (p.rooms.isNotEmpty && p.rooms != '0') ['الغرف', p.rooms],
      if (p.baths.isNotEmpty && p.baths != '0') ['الحمامات', p.baths],
      if (p.size.isNotEmpty && p.size != '0') ['المساحة', '${p.size} م²'],
      if (p.floor.isNotEmpty) ['الطابق', p.floor],
      if (p.deed.isNotEmpty) ['السند', p.deed],
      if (p.power.isNotEmpty) ['الكهرباء', p.power],
      if (p.water.isNotEmpty) ['الماء', p.water],
      if (p.publisher.isNotEmpty) ['المعلن', p.publisher],
    ];
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 300,
          actions: [Padding(padding: const EdgeInsets.all(6), child: FavButton(p.id))],
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(fit: StackFit.expand, children: [
              PageView.builder(
                itemCount: ph.isEmpty ? 1 : ph.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, i) => i == 0
                    ? Hero(tag: 'p${p.id}', child: Img(ph.isEmpty ? p.thumb : ph[0]))
                    : Img(ph[i]),
              ),
              if (ph.length > 1)
                Positioned(
                  bottom: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                    child: Text('${_page + 1} / ${ph.length}', style: const TextStyle(color: Colors.white)),
                  ),
                ),
            ]),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          sliver: SliverList.list(children: [
            Text(money(p.price) + (p.isRent ? ' / شهرياً' : ''),
                style: th.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            if (p.negotiable) Text('قابل للتفاوض', style: TextStyle(color: th.hintColor)),
            const SizedBox(height: 8),
            Text(p.title, style: th.textTheme.titleLarge),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(children: [
                  for (final f in facts)
                    ListTile(dense: true, title: Text(f[0], style: TextStyle(color: th.hintColor)), trailing: Text(f[1], style: th.textTheme.bodyLarge)),
                ]),
              ),
            ),
            if (p.desc.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('التفاصيل', style: th.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              SelectableText(p.desc, style: th.textTheme.bodyLarge?.copyWith(height: 1.6)),
            ],
            if (p.lat != null && p.lng != null && p.lat != 0) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                icon: const Icon(Icons.map_outlined),
                label: const Text('افتح الموقع بالخريطة'),
                onPressed: () => _go(Uri.parse('https://www.google.com/maps/search/?api=1&query=${p.lat},${p.lng}')),
              ),
            ],
            if (p.owner.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: Avatar(Social.instance.photoOf(p.owner)),
                  title: Text(Social.instance.nameOf(p.owner)),
                  subtitle: Text(p.publisher.isEmpty ? 'المعلن' : p.publisher),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProfileScreen(phone: p.owner))),
                ),
              ),
            ],
            const SizedBox(height: 8),
            TextButton.icon(
              icon: const Icon(Icons.share_outlined),
              label: const Text('مشاركة الإعلان'),
              onPressed: () => _go(Uri.parse('https://wa.me/?text=${Uri.encodeComponent('${p.title}\nhttps://ejari.site/?p=${p.id}')}')),
            ),
          ]),
        ),
      ]),
      bottomNavigationBar: p.phone.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.call),
                      label: const Text('اتصال'),
                      onPressed: () => _go(Uri.parse('tel:${p.phone}')),
                    ),
                  ),
                  if (Api.signedIn && p.owner.isNotEmpty && p.owner != Api.myPhone) ...[
                    const SizedBox(width: 10),
                    IconButton.filledTonal(
                      tooltip: 'رسالة',
                      icon: const Icon(Icons.chat_bubble_outline),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(threadKey: '${p.id}|${Api.myPhone}', prop: p))),
                    ),
                  ],
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.white),
                      icon: const Icon(Icons.chat),
                      label: const Text('واتساب'),
                      onPressed: () => _go(Uri.parse(
                          'https://wa.me/$_intl?text=${Uri.encodeComponent('مرحبا، بخصوص إعلانك على أجرلي: ${p.title}\nhttps://ejari.site/?p=${p.id}')}')),
                    ),
                  ),
                ]),
              ),
            ),
      backgroundColor: th.scaffoldBackgroundColor,
    );
  }
}
