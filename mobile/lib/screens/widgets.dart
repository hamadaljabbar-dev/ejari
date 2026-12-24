import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../core/i18n.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/favs.dart';
import '../core/fx.dart';
import '../core/models.dart';
import '../core/theme.dart';
import 'detail.dart';

class Img extends StatelessWidget {
  final String url;
  final BoxFit fit;
  const Img(this.url, {super.key, this.fit = BoxFit.cover});
  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).colorScheme.surfaceContainerHighest;
    if (url.isEmpty) return Container(color: bg, child: const Icon(Icons.home_outlined, size: 40));
    return CachedNetworkImage(
      imageUrl: url,
      fit: fit,
      memCacheWidth: 900,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (_, __) => Container(color: bg),
      errorWidget: (_, __, ___) => Container(color: bg, child: const Icon(Icons.broken_image_outlined)),
    );
  }
}

class FavButton extends StatefulWidget {
  final String id;
  const FavButton(this.id, {super.key});
  @override
  State<FavButton> createState() => _FavButtonState();
}

class _FavButtonState extends State<FavButton> {
  double _s = 1;
  String get id => widget.id;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Favs.instance,
        builder: (_, __) {
          final on = Favs.instance.has(id);
          return Material(
            color: const Color(0xCC121212),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () async {
                if (!on) Fx.ok(); else Fx.tap();
                setState(() => _s = 1.35);
                Favs.instance.toggle(id);
                await Future.delayed(const Duration(milliseconds: 160));
                if (mounted) setState(() => _s = 1);
              },
              child: SizedBox.square(
                dimension: 46,
                child: AnimatedScale(
                  scale: _s,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutBack,
                  child: Icon(on ? Icons.favorite : Icons.favorite_border, size: 21, color: on ? Colors.redAccent : Colors.white),
                ),
              ),
            ),
          );
        },
      );
}

class PropCard extends StatelessWidget {
  final Prop p;
  const PropCard(this.p, {super.key});
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = dark ? const Color(0xFF9DA7B8) : const Color(0xFF5C636E);
    final line = dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA);
    final wa = p.phone.replaceFirst(RegExp('^0'), '');
    Widget pill(Widget child, {Color? bg, Color? border}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999), border: border == null ? null : Border.all(color: border)),
          child: child,
        );
    return Pressable(child: FadeIn(child: Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Fx.tap();
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(p)));
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(fit: StackFit.expand, children: [
              Hero(tag: 'p${p.id}', child: Img(p.thumb)),
              Positioned(top: 12, left: 12, child: FavButton(p.id)),
              Positioned(
                top: 14,
                right: 14,
                child: pill(Text(p.typeLabel.tr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)), bg: const Color(0xCC121212)),
              ),
              if (Favs.instance.dropOf(p.id, p.price) > 0)
                Positioned(
                  bottom: 58,
                  right: 12,
                  child: pill(Text('🔻 ${'نزل السعر'.tr} ${money(Favs.instance.dropOf(p.id, p.price))}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11)), bg: const Color(0xFF22B07D)),
                ),
              if (!p.pinned && p.postedAt > 0 && DateTime.now().millisecondsSinceEpoch - p.postedAt < 86400000)
                Positioned(top: 50, right: 14, child: pill(const Text('✨ جديد', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11)), bg: const Color(0xFFF2662B))),
              if (p.pinned) Positioned(top: 50, right: 14, child: pill(Text('مميز'.tr, style: TextStyle(color: Color(0xFF121212), fontWeight: FontWeight.w700, fontSize: 11)), bg: kYellow)),
              Positioned(
                bottom: 12,
                right: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 10)]),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: money(p.price), style: GoogleFonts.notoKufiArabic(fontSize: 16, fontWeight: FontWeight.w800, color: const Color(0xFF121212))),
                    TextSpan(
                      text: '${p.isRent ? ' / شهرياً' : ''}${p.negotiable ? ' · قابل للتفاوض' : ''}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF121212)),
                    ),
                  ])),
                ),
              ),
              if (p.photos.length > 1)
                Positioned(
                  bottom: 14,
                  left: 12,
                  child: pill(
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('${p.photos.length}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 3),
                      const Icon(Icons.photo_camera_outlined, size: 13, color: Colors.white),
                    ]),
                    bg: const Color(0xB3121212),
                  ),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                if (p.city.isNotEmpty)
                  pill(
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.location_on_outlined, size: 14, color: kYellow),
                      const SizedBox(width: 3),
                      Text(p.city.tr, style: const TextStyle(color: kYellow, fontWeight: FontWeight.w700, fontSize: 13)),
                    ]),
                    bg: const Color(0xFF121212),
                  ),
                const Spacer(),
                if (p.size.isNotEmpty && p.size != '0') _Meta(Icons.straighten, '${p.size} م²'),
                if (p.rooms.isNotEmpty && p.rooms != '0') ...[const SizedBox(width: 12), _Meta(Icons.bed_outlined, p.rooms)],
                if (p.baths.isNotEmpty && p.baths != '0') ...[const SizedBox(width: 12), _Meta(Icons.bathtub_outlined, p.baths)],
              ]),
              const SizedBox(height: 8),
              Text(p.title.isEmpty ? (kTypeNames[p.type] ?? '') : p.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.notoKufiArabic(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                if (p.publisher.isNotEmpty)
                  pill(Text(p.publisher.tr, style: const TextStyle(color: Color(0xFF2266D6), fontSize: 12, fontWeight: FontWeight.w700)),
                      bg: const Color(0x1A2266D6), border: const Color(0x552266D6)),
                if (p.isRent && (p.water.isNotEmpty || p.power.isNotEmpty))
                  pill(Text('الماء والكهرباء: ${p.water.isNotEmpty ? p.water : p.power}', style: TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w600)),
                      border: line),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: _Btn('اتصال', Icons.call_outlined, const LinearGradient(colors: [kYellow, Color(0xFFE0B000)]), const Color(0xFF121212),
                      () => launchUrl(Uri.parse('tel:${p.phone}'))),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Btn('واتساب', Icons.chat, const LinearGradient(colors: [Color(0xFF25D366), Color(0xFF1EBE5A)]), Colors.white,
                      () => launchUrl(Uri.parse('https://wa.me/964$wa'), mode: LaunchMode.externalApplication)),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    )));
  }
}

class _Btn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Gradient g;
  final Color fg;
  final VoidCallback onTap;
  const _Btn(this.label, this.icon, this.g, this.fg, this.onTap);
  @override
  Widget build(BuildContext context) => Material(
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(gradient: g),
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 46,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: 6),
                Text(label.tr, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 15)),
              ]),
            ),
          ),
        ),
      );
}

class _Meta extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Meta(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: Theme.of(context).hintColor),
        const SizedBox(width: 3),
        Text(text.tr, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
      ]);
}

/// Empty page as on the site: a glowing coloured circle, a title, a line and an optional button.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, sub, action;
  final VoidCallback? onAction;
  const EmptyState({super.key, required this.icon, required this.color, required this.title, this.sub = '', this.action = '', this.onAction});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        child: Column(children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [color.withValues(alpha: .75), color]),
              boxShadow: [BoxShadow(color: color.withValues(alpha: .35), blurRadius: 30, spreadRadius: 6)],
            ),
            child: Icon(icon, size: 52, color: Colors.white),
          ),
          const SizedBox(height: 18),
          Text(title.tr, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(sub.tr, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor))),
          if (action.isNotEmpty && onAction != null)
            Padding(padding: const EdgeInsets.only(top: 16), child: SizedBox(width: double.infinity, height: 48, child: FilledButton(onPressed: onAction, child: Text(action.tr)))),
        ]),
      );
}


/// A small horizontal card: photo, price, title. Used for "recently viewed" and "similar".
class MiniCard extends StatelessWidget {
  final Prop p;
  const MiniCard(this.p, {super.key});
  @override
  Widget build(BuildContext context) => Pressable(
        child: GestureDetector(
          onTap: () {
            Fx.tap();
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(p)));
          },
          child: Container(
            width: 150,
            margin: const EdgeInsetsDirectional.only(end: 10),
            decoration: BoxDecoration(color: Theme.of(context).cardTheme.color, borderRadius: BorderRadius.circular(14)),
            clipBehavior: Clip.antiAlias,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(height: 96, width: 150, child: Img(p.thumb)),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(money(p.price), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// A titled horizontal strip of [MiniCard]s; nothing when [list] is empty.
class MiniStrip extends StatelessWidget {
  final String title;
  final List<Prop> list;
  const MiniStrip(this.title, this.list, {super.key});
  @override
  Widget build(BuildContext context) => list.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(title.tr, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            const SizedBox(height: 8),
            SizedBox(
              height: 150,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [for (final p in list) FadeIn(child: MiniCard(p))]),
            ),
          ]),
        );
}
