import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/models.dart';
import 'detail.dart';
import 'home.dart';
import 'post.dart';
import 'widgets.dart';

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
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('تعديل'), onTap: () => Navigator.pop(c, 'edit')),
          if (p.approved) ListTile(leading: const Icon(Icons.visibility_outlined), title: const Text('عرض الإعلان'), onTap: () => Navigator.pop(c, 'view')),
          for (final e in kStatus.entries)
            if (e.key != p.status)
              ListTile(leading: const Icon(Icons.flag_outlined), title: Text('حطه ${e.value}'), onTap: () => Navigator.pop(c, 'st:${e.key}')),
          ListTile(leading: const Icon(Icons.autorenew), title: const Text('تجديد'), onTap: () => Navigator.pop(c, 'renew')),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
            title: const Text('حذف', style: TextStyle(color: Colors.redAccent)),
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
        msg.showSnackBar(const SnackBar(content: Text('التجديد المدفوع متوفر قريباً. حالياً: حطه مباع ورجعه متاح')));
      } else if (a == 'del') {
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            content: const Text('حذف الإعلان؟'),
            actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('احذف'))],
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
        msg.showSnackBar(const SnackBar(content: Text('تم الحفظ')));
      }
    } catch (_) {
      msg.showSnackBar(const SnackBar(content: Text('تعذر الحفظ، تأكد من الإنترنت')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('إعلاناتي')),
        body: ListenableBuilder(
          listenable: Listings.instance,
          builder: (context, _) {
            final me = Api.myPhone;
            final l = Listings.instance.all.where((p) => p.owner == me).toList();
            if (Listings.instance.loading && l.isEmpty) return const Center(child: CircularProgressIndicator());
            return RefreshIndicator(
              onRefresh: Listings.instance.load,
              child: l.isEmpty
                  ? ListView(children: const [SizedBox(height: 160), Center(child: Text('ما عندك إعلانات بعد'))])
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: l.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final p = l[i];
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
