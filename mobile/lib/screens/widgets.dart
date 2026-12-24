import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/favs.dart';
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

class FavButton extends StatelessWidget {
  final String id;
  const FavButton(this.id, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Favs.instance,
        builder: (_, __) {
          final on = Favs.instance.has(id);
          return IconButton.filledTonal(
            style: IconButton.styleFrom(backgroundColor: Colors.black45),
            icon: Icon(on ? Icons.favorite : Icons.favorite_border, color: on ? Colors.redAccent : Colors.white),
            onPressed: () => Favs.instance.toggle(id),
          );
        },
      );
}

class PropCard extends StatelessWidget {
  final Prop p;
  const PropCard(this.p, {super.key});
  @override
  Widget build(BuildContext context) {
    final th = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(p))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 16 / 10,
            child: Stack(fit: StackFit.expand, children: [
              Hero(tag: 'p${p.id}', child: Img(p.thumb)),
              Positioned(top: 8, left: 8, child: FavButton(p.id)),
              Positioned(
                top: 10,
                right: 10,
                child: _Tag(p.typeLabel),
              ),
              if (p.pinned) const Positioned(bottom: 10, right: 10, child: _Tag('مميز')),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(money(p.price) + (p.isRent ? ' / شهرياً' : ''),
                  style: th.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: th.textTheme.bodyLarge),
              const SizedBox(height: 6),
              Wrap(spacing: 12, runSpacing: 4, children: [
                _Meta(Icons.place_outlined, p.city.isEmpty ? p.gov : p.city),
                if (p.rooms.isNotEmpty && p.rooms != '0') _Meta(Icons.bed_outlined, '${p.rooms} غرف'),
                if (p.size.isNotEmpty && p.size != '0') _Meta(Icons.square_foot, '${p.size} م²'),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  const _Tag(this.text);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: const TextStyle(color: kBlack, fontWeight: FontWeight.w700, fontSize: 12)),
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
        Text(text, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
      ]);
}
