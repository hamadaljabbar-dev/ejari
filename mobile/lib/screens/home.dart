import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/favs.dart';
import '../core/models.dart';
import 'stories.dart';
import 'widgets.dart';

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

class _HomeScreenState extends State<HomeScreen> {
  String _purpose = ''; // '', rent, sale
  String _type = '';
  String _city = '';
  String _q = '';

  @override
  void initState() {
    super.initState();
    final l = Listings.instance;
    if (l.all.isEmpty && !l.loading) l.load();
  }

  List<Prop> _filtered(List<Prop> all) => all.where((p) {
        if (!p.visible) return false;
        if (widget.favsOnly && !Favs.instance.has(p.id)) return false;
        if (_purpose.isNotEmpty && p.purpose != _purpose) return false;
        if (_type.isNotEmpty && p.type != _type) return false;
        if (_city.isNotEmpty && p.city != _city) return false;
        if (_q.isNotEmpty && !('${p.title} ${p.city} ${p.desc}').contains(_q)) return false;
        return true;
      }).toList();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Listings.instance, Favs.instance]),
      builder: (context, _) {
        final l = Listings.instance;
        final list = _filtered(l.all);
        final cities = {for (final p in l.all) if (p.city.isNotEmpty) p.city}.toList()..sort();
        return RefreshIndicator(
          onRefresh: l.load,
          child: CustomScrollView(slivers: [
            SliverAppBar(
              floating: true,
              snap: true,
              title: Row(children: [
                Image.asset('assets/icon.png', width: 30, height: 30),
                const SizedBox(width: 8),
                Text(widget.favsOnly ? 'المفضلة' : 'أجرلي', style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
              actions: [
                if (!widget.favsOnly)
                  IconButton(
                    tooltip: 'ريلز',
                    icon: const Icon(Icons.slow_motion_video),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReelsScreen())),
                  ),
              ],
            ),
            if (!widget.favsOnly) const SliverToBoxAdapter(child: StoryRow()),
            if (!widget.favsOnly)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: TextField(
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'دوّر على منطقة أو نوع عقار'),
                    onChanged: (v) => setState(() => _q = v.trim()),
                  ),
                ),
              ),
            if (!widget.favsOnly)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 48,
                  child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                    for (final e in const [['', 'الكل'], ['rent', 'للإيجار'], ['sale', 'للبيع']])
                      _chip(e[1], _purpose == e[0], () => setState(() => _purpose = e[0])),
                    const VerticalDivider(width: 16, indent: 12, endIndent: 12),
                    for (final e in kTypeNames.entries)
                      _chip(e.value, _type == e.key, () => setState(() => _type = _type == e.key ? '' : e.key)),
                  ]),
                ),
              ),
            if (!widget.favsOnly && cities.isNotEmpty)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 48,
                  child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                    _chip('كل المناطق', _city.isEmpty, () => setState(() => _city = '')),
                    for (final c in cities) _chip(c, _city == c, () => setState(() => _city = _city == c ? '' : c)),
                  ]),
                ),
              ),
            if (l.loading && l.all.isEmpty)
              const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
            else if (l.error != null && l.all.isEmpty)
              SliverFillRemaining(child: Center(child: Text(l.error!)))
            else if (list.isEmpty)
              SliverFillRemaining(
                  child: Center(child: Text(widget.favsOnly ? 'ما حفظت أي إعلان بعد. اضغط ♡ على أي إعلان' : 'ماكو إعلانات بهذا البحث')))
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                sliver: SliverList.separated(
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 14),
                  itemBuilder: (_, i) => PropCard(list[i]),
                ),
              ),
          ]),
        );
      },
    );
  }

  Widget _chip(String label, bool on, VoidCallback tap) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: ChoiceChip(label: Text(label), selected: on, onSelected: (_) => tap(), showCheckmark: false),
      );
}
