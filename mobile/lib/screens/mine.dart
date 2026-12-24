import 'package:flutter/material.dart';
import '../core/i18n.dart';

import '../core/api.dart';
import '../core/models.dart';
import 'detail.dart';
import 'home.dart';
import 'post.dart';
import 'widgets.dart';
import 'web_page.dart';
import '../core/theme.dart';

class MineScreen extends StatelessWidget {
  const MineScreen({super.key});

  String _state(Prop p) {
    if (p.pending) return 'قيد المراجعة';
    if (p.rejected) return 'مرفوض';
    if (!p.fresh()) return 'منتهي';
    return p.statusLabel;
  }

  Color _color(Prop p) {
    if (p.pending) return Colors.orange;
    if (p.rejected || !p.fresh()) return Colors.redAccent;
    return p.status == 'a' ? Colors.green : Colors.grey;
  }

  Future<void> _menu(BuildContext context, Prop p) async {
    final a = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.edit_outlined), title: Text('تعديل'.tr), onTap: () => Navigator.pop(c, 'edit')),
          if (p.approved) ListTile(leading: const Icon(Icons.visibility_outlined), title: Text('عرض الإعلان'.tr), onTap: () => Navigator.pop(c, 'view')),
          for (final e in kStatus.entries)
            if (e.key != p.status)
              ListTile(leading: const Icon(Icons.flag_outlined), title: Text('حطه ${e.value}'), onTap: () => Navigator.pop(c, 'st:${e.key}')),
          ListTile(leading: const Icon(Icons.autorenew), title: Text('تجديد'.tr), onTap: () => Navigator.pop(c, 'renew')),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
            title: Text('حذف'.tr, style: TextStyle(color: Colors.redAccent)),
            onTap: () => Navigator.pop(c, 'del'),
          ),
        ]),
      ),
    );
    if (a == null || !context.mounted) return;
    final msg = ScaffoldMessenger.of(context);
    try {
      if (a == 'edit') {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostScreen(edit: p)));
      } else if (a == 'view') {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(p)));
      } else if (a == 'renew') {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => WebPage(path: '?a=mine', title: 'تجديد'.tr)));
      } else if (a == 'del') {
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            content: Text('حذف الإعلان؟'.tr),
            actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text('لا'.tr)), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('احذف'.tr))],
          ),
        );
        if (ok == true) {
          await Api.deleteProp(p);
          await Listings.instance.load();
        }
      } else if (a.startsWith('st:')) {
        final st = a.substring(3);
        await Api.updateProp(p, {'st': st, if (st == 'r' || st == 's') 'dt': DateTime.now().millisecondsSinceEpoch});
        await Listings.instance.load();
        msg.showSnackBar(SnackBar(content: Text('تم الحفظ'.tr)));
      }
    } catch (_) {
      msg.showSnackBar(SnackBar(content: Text('تعذر الحفظ، تأكد من الإنترنت'.tr)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('إعلاناتي'.tr)),
        body: ListenableBuilder(
          listenable: Listings.instance,
          builder: (context, _) {
            final me = Api.myPhone;
            final l = Listings.instance.all.where((p) => p.owner == me).toList();
            if (Listings.instance.loading && l.isEmpty) return const Center(child: CircularProgressIndicator());
            return RefreshIndicator(
              onRefresh: Listings.instance.load,
              child: l.isEmpty
                  ? ListView(children: [SizedBox(height: 160), Center(child: Text('ما عندك إعلانات بعد'.tr))])
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: l.length + 1,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, j) {
                        if (j == 0) return _MineStats(l);
                        final p = l[j - 1];
                        return Card(
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _menu(context, p),
                            child: Row(children: [
                              SizedBox(width: 110, height: 90, child: Img(p.thumb)),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    Text(money(p.price), style: TextStyle(color: Theme.of(context).hintColor)),
                                    const SizedBox(height: 4),
                                    Row(children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(color: _color(p).withValues(alpha: .15), borderRadius: BorderRadius.circular(10)),
                                        child: Text(_state(p), style: TextStyle(color: _color(p), fontSize: 12, fontWeight: FontWeight.w700)),
                                      ),
                                      const SizedBox(width: 8),
                                      if (p.approved && p.fresh()) Text('باقي ${p.daysLeft()} يوم', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                                    ]),
                                    if (p.rejected && p.rejectReason.isNotEmpty)
                                      Text('سبب الرفض: ${p.rejectReason}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                                  ]),
                                ),
                              ),
                              const Icon(Icons.more_vert),
                            ]),
                          ),
                        );
                      },
                    ),
            );
          },
        ),
      );
}


/// «إحصائيات إعلاناتك» with a 7/30-day switch, from the same my_stats numbers the site shows.
class _MineStats extends StatefulWidget {
  final List<Prop> mine;
  const _MineStats(this.mine);
  @override
  State<_MineStats> createState() => _MineStatsState();
}

class _MineStatsState extends State<_MineStats> {
  bool _30 = true;
  List<Map>? _r;

  @override
  void initState() {
    super.initState();
    sb.rpc('my_stats').then((r) {
      if (mounted) setState(() => _r = [for (final x in r as List) x as Map]);
    }).catchError((_) {});
  }

  int _n(String k, [String? pid]) => (_r ?? const [])
      .where((x) => x['k'] == k && (pid == null || '${x['pid']}' == pid))
      .fold(0, (a, x) => a + (int.tryParse('${x[_30 ? 'n30' : 'n7']}') ?? 0));

  @override
  Widget build(BuildContext context) {
    final v = _n('v'), c = _n('c'), w = _n('w');
    Prop? top;
    var tv = 0;
    for (final p in widget.mine) {
      final n = _n('v', p.id);
      if (n > tv) (tv, top) = (n, p);
    }
    Widget box(String n, String t, IconData ic) => Expanded(
          child: Container(
            margin: const EdgeInsets.all(4),
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              Text(n, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF7A6200))),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(ic, size: 15), const SizedBox(width: 4), Text(t.tr)]),
            ]),
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('📊 ${'إحصائيات إعلاناتك'.tr}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            for (final d in [7, 30])
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(showCheckmark: false, selectedColor: kYellow, label: Text('$d ${'يوم'.tr}'), selected: _30 == (d == 30), onSelected: (_) => setState(() => _30 = d == 30)),
              ),
          ]),
          const SizedBox(height: 8),
          Row(children: [box('$v', 'مشاهدة', Icons.visibility_outlined), box('$c', 'اتصال', Icons.call_outlined), box('$w', 'واتساب', Icons.chat_outlined)]),
          const SizedBox(height: 8),
          if (v > 0)
            Text('${'نسبة التواصل'.tr}: ${((c + w) * 100 / v).round()}% ${'من المشاهدين تواصلوا وياك'.tr}', style: const TextStyle(fontSize: 13)),
          if (top != null) Text('⚡ ${'أكثر إعلان مشاهدة'.tr}: ${top.title} ($tv)', style: const TextStyle(fontSize: 13)),
        ]),
      ),
    );
  }
}
