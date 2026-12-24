import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/theme.dart';

/// The user's saved searches (the site's «عمليات البحث المحفوظة»), stored in the shared `searches` table.
class SavedSearchesScreen extends StatefulWidget {
  const SavedSearchesScreen({super.key});
  @override
  State<SavedSearchesScreen> createState() => _SavedSearchesScreenState();
}

class _SavedSearchesScreenState extends State<SavedSearchesScreen> {
  List<Map<String, dynamic>>? _l;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await sb.from('searches').select('id,data').eq('data->>u', Api.myPhone);
      if (mounted) setState(() => _l = [for (final x in r) Map<String, dynamic>.from(x)]);
    } catch (_) {
      if (mounted) setState(() => _l = []);
    }
  }

  Future<void> _toggle(Map r) async {
    final d = Map<String, dynamic>.from(r['data'] as Map);
    if (d['off'] == 1) {
      d.remove('off');
    } else {
      d['off'] = 1;
    }
    try {
      await sb.from('searches').update({'data': d}).eq('id', '${r['id']}');
    } catch (_) {}
    _load();
  }

  Future<void> _del(String id) async {
    try {
      await sb.from('searches').delete().eq('id', id);
    } catch (_) {}
    _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text('عمليات البحث المحفوظة'.tr, style: GoogleFonts.notoKufiArabic(fontSize: 24, fontWeight: FontWeight.w800, color: const Color(0xFF7A6200))),
          Text('لما ينزل إعلان جديد يطابق أي بحث هنا يوصلك إشعار.'.tr, style: TextStyle(color: Theme.of(context).hintColor)),
          const SizedBox(height: 20),
          if (_l == null)
            const Center(child: CircularProgressIndicator())
          else if (_l!.isEmpty) ...[
            const SizedBox(height: 30),
            const Center(child: CircleAvatar(radius: 52, backgroundColor: Color(0xFF8A4FD3), child: Icon(Icons.notifications_none, size: 50, color: Colors.white))),
            const SizedBox(height: 18),
            Center(child: Text('ماكو عمليات بحث محفوظة'.tr, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            const SizedBox(height: 6),
            Center(child: Text('فلتر من الرئيسية واضغط «نبّهني بإعلانات مثل هذي»'.tr, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor))),
          ] else
            for (final r in _l!)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('${(r['data'] as Map)['name'] ?? ''}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    if ((r['data'] as Map)['off'] == 1) Text('التنبيه موقوف'.tr, style: TextStyle(color: Theme.of(context).hintColor)),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: FilledButton.tonal(
                          onPressed: () => _toggle(r),
                          child: Text(((r['data'] as Map)['off'] == 1 ? 'شغّل التنبيه' : 'إيقاف التنبيه').tr),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.tonal(
                          style: FilledButton.styleFrom(foregroundColor: Colors.redAccent),
                          onPressed: () => _del('${r['id']}'),
                          child: Text('حذف'.tr),
                        ),
                      ),
                    ]),
                  ]),
                ),
              ),
        ]),
      );
}
