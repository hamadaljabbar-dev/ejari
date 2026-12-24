import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/places.dart';
import '../core/theme.dart';
import 'map_pick.dart';
import 'sections.dart';
import 'widgets.dart';

// Labels copied from the web app (M24K, DLKS, DLTY, DLST, SVT, SVS, VHC).
const kPlaceCats = {'ph': 'صيدلية', 'sm': 'سوبرماركت', 'rs': 'مطعم', 'bk': 'مخبز', 'fu': 'وقود', 'cr': 'سيارات وتصليح', 'hl': 'صحة وطوارئ', 'ot': 'خدمات ثانية'};
const kDlvKinds = {'water': '💧 ماء صافي (RO)', 'gas': '🔥 غاز', 'groc': '🛒 مسواك', 'oil': '🛢️ نفط أبيض'};
const kDlvStatus = {'new': 'بانتظار رد المزود', 'acc': 'قبل المزود طلبك', 'way': 'بالطريق إلك', 'done': 'تم التسليم', 'rej': 'اعتذر المزود', 'cx': 'ملغي'};
const kServices = {
  'el': '⚡ كهرباء', 'wt': '💧 ماء', 'net': '📶 إنترنت', 'cl': '🧹 تنظيف', 'mv': '🚚 نقل أثاث', 'pt': '🎨 صبغ', 'cp': '🔨 نجارة',
  'sw': '🚰 تسليك مجاري', 'cn': '👷 عمال بناء وتفليش', 'rb': '🚛 رفع أنقاض', 'ac': '❄️ نصب مكيفات', 'bs': '⚒️ حدادة', 'tl': '🧱 سيراميك', 'ot': '🛠️ خدمات أخرى',
};
const kSvStatus = {'new': 'جديد', 'prog': 'قيد التنفيذ', 'done': 'تم', 'cx': 'ملغي'};
const kVehicles = {'st': '🛺 ستوتة', 'kk': '🛻 حمل كيا', 'pk': '🛻 بيك أب', 'tr': '🚚 شاحنة', 'dp': '🚛 قلاب'};
const kDays = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];

void snack(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

bool needLogin(BuildContext c) {
  if (Api.signedIn) return false;
  snack(c, 'سجّل دخولك من «حسابي» حتى تكمل');
  return true;
}

Future<void> openUrl(String u) => launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
String waLink(String ph, [String text = '']) => 'https://wa.me/964${ph.replaceFirst(RegExp('^0'), '')}${text.isEmpty ? '' : '?text=${Uri.encodeComponent(text)}'}';
final _phoneRe = RegExp(r'^07\d{9}$');

/// RPC error text: Postgres raises a code word inside the message.
String rpcErr(Object e, Map<String, String> m, String fallback) {
  final s = e is PostgrestException ? e.message : '$e';
  for (final k in m.keys) {
    if (s.contains(k)) return m[k]!;
  }
  return fallback;
}

Future<(double, double)?> myPosition(BuildContext context) async {
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
  if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
    if (context.mounted) snack(context, 'اسمح للتطبيق بالموقع من الإعدادات');
    return null;
  }
  try {
    final x = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(timeLimit: Duration(seconds: 20)));
    return (double.parse(x.latitude.toStringAsFixed(5)), double.parse(x.longitude.toStringAsFixed(5)));
  } catch (_) {
    if (context.mounted) snack(context, 'تعذر تحديد الموقع. شغّل الـ GPS وجرّب مرة ثانية');
    return null;
  }
}

Widget areaDropdown(String v, ValueChanged<String> on, {String label = 'المنطقة'}) => DropdownButtonFormField<String>(
      initialValue: v.isEmpty ? null : v,
      decoration: InputDecoration(labelText: label),
      items: [for (final a in kAreas) DropdownMenuItem(value: a[0] as String, child: Text(a[0] as String))],
      onChanged: (x) => on(x ?? ''),
    );

Widget chips(Map<String, String> m, String v, ValueChanged<String> on) => Wrap(spacing: 8, runSpacing: 4, children: [
      for (final e in m.entries) ChoiceChip(label: Text(e.value), selected: v == e.key, showCheckmark: false, onSelected: (_) => on(e.key)),
    ]);

class _Bottom extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback onTap;
  const _Bottom(this.label, this.busy, this.onTap);
  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(onPressed: busy ? null : onTap, child: busy ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : Text(label)),
        ),
      );
}

// ======================= post a car

class CarPostScreen extends StatefulWidget {
  const CarPostScreen({super.key});
  @override
  State<CarPostScreen> createState() => _CarPostScreenState();
}

class _CarPostScreenState extends State<CarPostScreen> {
  final _mk = TextEditingController(), _md = TextEditingController(), _yr = TextEditingController(), _km = TextEditingController();
  final _p = TextEditingController(), _cl = TextEditingController(), _d = TextEditingController();
  String _fu = 'b', _gb = 'a', _cd = 'f', _cu = 'i', _pl = 'p', _og = '', _g = 'كركوك', _ar = '';
  bool _neg = false, _busy = false;
  final List<XFile> _ph = [];
  XFile? _vd;

  Future<void> _send() async {
    final yr = int.tryParse(_yr.text.trim()) ?? 0, price = int.tryParse(_p.text.trim());
    if (_mk.text.trim().length < 2 || _md.text.trim().isEmpty) return snack(context, 'اكتب الشركة والموديل');
    if (yr < 1980 || yr > DateTime.now().year + 1) return snack(context, 'سنة الصنع غير صحيحة');
    if (price == null || price < 0) return snack(context, 'اكتب السعر بالأرقام');
    if (_ph.isEmpty) return snack(context, 'أضف صورة وحدة على الأقل');
    setState(() => _busy = true);
    try {
      final urls = [for (final f in _ph) await Api.upload(await f.readAsBytes(), 'jpg', 'image/jpeg')];
      final vd = _vd == null ? '' : await Api.upload(await _vd!.readAsBytes(), 'mp4', 'video/mp4');
      final r = await sb.rpc('cars_add', params: {
        'p': {
          'mk': _mk.text.trim(), 'md': _md.text.trim(), 'yr': yr, 'km': int.tryParse(_km.text.trim()) ?? 0, 'fu': _fu, 'gb': _gb, 'cl': _cl.text.trim(),
          'cd': _cd, 'g': _g, 'ar': _g == 'كركوك' ? _ar : '', 'p': price, 'cu': _cu, 'neg': _neg ? 1 : 0, 'd': _d.text.trim(), 'ph': urls, 'vd': vd,
          'pl': _pl, 'pn': '', 'og': _og, 'sn': '',
        }
      });
      final d = r is Map ? r : const {};
      if (d['ok'] == true) {
        if (mounted) {
          snack(context, 'تم نشر إعلانك');
          Navigator.of(context).pop();
        }
        return;
      }
      if (mounted) snack(context, d['err'] == 'limit' ? 'وصلت للحد الأقصى للإعلانات الفعالة' : d['err'] == 'auth' ? 'سجّل دخولك حتى تنشر' : 'تعذر النشر، تأكد من البيانات');
    } catch (_) {
      if (mounted) snack(context, 'تعذر النشر، تأكد من الإنترنت');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('أضف سيارة')),
        body: AbsorbPointer(
          absorbing: _busy,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            PhotoStrip(_ph, max: 10, onChanged: () => setState(() {})),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final v = await ImagePicker().pickVideo(source: ImageSource.gallery, maxDuration: const Duration(seconds: 90));
                if (v == null) return;
                if (await v.length() > 60 * 1024 * 1024) {
                  if (context.mounted) snack(context, 'حجم الفيديو كبير (الحد 60 ميغا)');
                  return;
                }
                setState(() => _vd = v);
              },
              icon: const Icon(Icons.videocam_outlined),
              label: Text(_vd == null ? 'أضف فيديو (اختياري)' : 'تم اختيار الفيديو ✓'),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: TextField(controller: _mk, decoration: const InputDecoration(labelText: 'الشركة', hintText: 'تويوتا'))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _md, decoration: const InputDecoration(labelText: 'الموديل', hintText: 'كامري'))),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(controller: _yr, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'سنة الصنع'))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _km, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'العداد (كم)'))),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(controller: _p, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: _cu == 'u' ? 'السعر (دولار)' : 'السعر (دينار)'))),
              const SizedBox(width: 8),
              SegmentedButton<String>(
                segments: const [ButtonSegment(value: 'i', label: Text('دينار')), ButtonSegment(value: 'u', label: Text('دولار'))],
                selected: {_cu},
                onSelectionChanged: (v) => setState(() => _cu = v.first),
              ),
            ]),
            CheckboxListTile(value: _neg, onChanged: (v) => setState(() => _neg = v ?? false), title: const Text('قابل للتفاوض'), contentPadding: EdgeInsets.zero),
            const Text('الوقود'),
            chips(kFuel, _fu, (v) => setState(() => _fu = v)),
            const SizedBox(height: 8),
            const Text('القير'),
            chips(kGear, _gb, (v) => setState(() => _gb = v)),
            const SizedBox(height: 8),
            const Text('الحالة'),
            chips(kCarCond, _cd, (v) => setState(() => _cd = v)),
            const SizedBox(height: 8),
            const Text('اللوحة'),
            chips(kPlate, _pl, (v) => setState(() => _pl = v)),
            const SizedBox(height: 8),
            const Text('المنشأ'),
            chips({'': 'غير محدد', ...kOrigin}, _og, (v) => setState(() => _og = v)),
            const SizedBox(height: 10),
            TextField(controller: _cl, decoration: const InputDecoration(labelText: 'اللون')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _g,
              decoration: const InputDecoration(labelText: 'المحافظة'),
              items: [for (final g in kGovs.keys) DropdownMenuItem(value: g, child: Text(g))],
              onChanged: (v) => setState(() => _g = v ?? _g),
            ),
            if (_g == 'كركوك') ...[const SizedBox(height: 10), areaDropdown(_ar, (v) => setState(() => _ar = v))],
            const SizedBox(height: 10),
            TextField(controller: _d, maxLines: 4, decoration: const InputDecoration(hintText: 'تفاصيل (اختياري)')),
          ]),
        ),
        bottomNavigationBar: _Bottom('نشر الإعلان', _busy, _send),
      );
}

/// Picked photos with an add button; long-press a photo to remove it.
class PhotoStrip extends StatelessWidget {
  final List<XFile> files;
  final int max;
  final VoidCallback onChanged;
  const PhotoStrip(this.files, {super.key, required this.max, required this.onChanged});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: 90,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            if (files.length < max)
              SizedBox(
                width: 90,
                child: OutlinedButton(
                  onPressed: () async {
                    final l = await ImagePicker().pickMultiImage(maxWidth: 1400, maxHeight: 1400, imageQuality: 80, limit: max - files.length);
                    files.addAll(l.take(max - files.length));
                    onChanged();
                  },
                  child: Text('📷 ${files.length}/$max'),
                ),
              ),
            for (var i = 0; i < files.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: GestureDetector(
                  onLongPress: () {
                    files.removeAt(i);
                    onChanged();
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: FutureBuilder(
                      future: files[i].readAsBytes(),
                      builder: (_, s) => s.hasData ? Image.memory(s.data!, width: 90, height: 90, fit: BoxFit.cover, cacheWidth: 200) : const SizedBox(width: 90),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        if (files.isNotEmpty) const Text('اضغط مطولاً على الصورة حتى تشيلها', style: TextStyle(fontSize: 12)),
      ]);
}

// ======================= post a job

class JobPostScreen extends StatefulWidget {
  const JobPostScreen({super.key});
  @override
  State<JobPostScreen> createState() => _JobPostScreenState();
}

class _JobPostScreenState extends State<JobPostScreen> {
  final _t = TextEditingController(), _co = TextEditingController(), _cat = TextEditingController(), _sal = TextEditingController();
  final _d = TextEditingController(), _cp = TextEditingController();
  String _ty = 'f', _wt = '', _g = 'كركوك', _ar = '';
  double? _la, _lo;
  bool _busy = false;

  Future<void> _send() async {
    if (_t.text.trim().length < 3 || _d.text.trim().length < 10) return snack(context, 'اكتب المسمى والتفاصيل (10 أحرف على الأقل)');
    if (_cp.text.trim().isNotEmpty && !_phoneRe.hasMatch(_cp.text.trim())) return snack(context, 'رقم التواصل غير صحيح');
    setState(() => _busy = true);
    try {
      final o = {
        't': _t.text.trim(), 'co': _co.text.trim(), 'cat': _cat.text.trim(), 'g': _g, 'ar': _ar, 'ty': _ty, 'sal': _sal.text.trim(),
        'd': _d.text.trim(), 'cp': _cp.text.trim(), 'wt': _wt, if (_la != null) 'la': _la, if (_lo != null) 'lo': _lo,
      };
      final r = await sb.rpc('jobs_add', params: {'p': o});
      final d = r is Map ? r : const {};
      if (d['ok'] == true) {
        if (mounted) {
          snack(context, 'تم نشر الوظيفة');
          Navigator.of(context).pop();
        }
        return;
      }
      if (mounted) snack(context, d['err'] == 'limit' ? 'وصلت للحد الأقصى للوظائف الفعالة' : d['err'] == 'auth' ? 'سجّل دخولك' : 'تعذر النشر، تأكد من البيانات');
    } catch (_) {
      if (mounted) snack(context, 'تعذر النشر، تأكد من الإنترنت');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('انشر وظيفة')),
        body: AbsorbPointer(
          absorbing: _busy,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextField(controller: _t, decoration: const InputDecoration(labelText: 'المسمى الوظيفي', hintText: 'محاسب، سائق، بائع...')),
            const SizedBox(height: 10),
            TextField(controller: _co, decoration: const InputDecoration(labelText: 'اسم الجهة (اختياري)')),
            const SizedBox(height: 10),
            TextField(controller: _cat, decoration: const InputDecoration(labelText: 'المجال (اختياري)')),
            const SizedBox(height: 10),
            const Text('نوع المكان'),
            chips({'': 'غير محدد', ...kWorkplace}, _wt, (v) => setState(() => _wt = v)),
            const SizedBox(height: 8),
            const Text('نوع الدوام'),
            chips(kJobType, _ty, (v) => setState(() => _ty = v)),
            const SizedBox(height: 10),
            TextField(controller: _sal, maxLength: 40, decoration: const InputDecoration(labelText: 'الراتب (اختياري)')),
            DropdownButtonFormField<String>(
              initialValue: _g,
              decoration: const InputDecoration(labelText: 'المحافظة'),
              items: [for (final g in kGovs.keys) DropdownMenuItem(value: g, child: Text(g))],
              onChanged: (v) => setState(() => _g = v ?? _g),
            ),
            if (_g == 'كركوك') ...[const SizedBox(height: 10), areaDropdown(_ar, (v) => setState(() => _ar = v))],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final p = await pickPoint(context);
                if (p != null) setState(() {
                  _la = p.$1;
                  _lo = p.$2;
                });
              },
              icon: const Icon(Icons.my_location),
              label: Text(_la == null ? 'حدد الموقع على الخريطة (اختياري)' : 'تم تحديد الموقع ✓'),
            ),
            const SizedBox(height: 10),
            TextField(controller: _d, maxLines: 5, maxLength: 2000, decoration: const InputDecoration(hintText: 'تفاصيل الوظيفة والمتطلبات')),
            TextField(controller: _cp, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رقم للتواصل (اختياري)', hintText: '07XXXXXXXXX')),
          ]),
        ),
        bottomNavigationBar: _Bottom('انشر', _busy, _send),
      );
}

// ======================= lines (commute)

class LinesScreen extends StatefulWidget {
  const LinesScreen({super.key});
  @override
  State<LinesScreen> createState() => _LinesScreenState();
}

class _LinesScreenState extends State<LinesScreen> {
  List<Map<String, dynamic>> _l = [];
  bool _loading = true;
  String _k = 'd', _area = '';
  final Map<String, String> _phones = {};

  static const _errs = {
    'login': 'سجّل دخولك حتى تكمل', 'shown': 'رقمه ظاهر، ما تحتاج تطلب', 'own_post': 'هذا إعلانك', 'not_found': 'هذا الإعلان مو متاح هسه',
    'rate': 'وصلت للحد الأقصى من طلبات الأرقام اليوم، جرب بكرة', 'denied': 'ما تكدر تشوف هذا الرقم هسه', 'not_driver': 'لازم تنشر خط كابتن حتى تطلب أرقام',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await sb.from('ln_posts').select('data');
      _l = [for (final x in r) Map<String, dynamic>.from(x['data'] as Map)]..sort((a, b) => (b['ts'] as num? ?? 0).compareTo(a['ts'] as num? ?? 0));
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _phone(Map<String, dynamic> p) async {
    if (needLogin(context)) return;
    final id = '${p['id']}';
    try {
      if ('${p['sh']}' == '1') {
        final r = await sb.rpc('ln_phone', params: {'p_post': id});
        setState(() => _phones[id] = '$r');
      } else {
        await sb.rpc('ln_ask', params: {'p_post': id});
        if (mounted) snack(context, 'تم إرسال الطلب، راح يوصلك تنبيه إذا وافق');
      }
    } catch (e) {
      if (mounted) snack(context, rpcErr(e, _errs, 'صار خطأ، تأكد من الإنترنت وجرب مرة ثانية'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _l.where((p) => p['k'] == _k && (_area.isEmpty || p['fa'] == _area)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('الخطوط'), actions: [
        TextButton(
          onPressed: () {
            if (!needLogin(context)) Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LinesMineScreen())).then((_) => _load());
          },
          child: const Text('خطوطي'),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: kYellow,
        foregroundColor: kBlack,
        onPressed: () {
          if (needLogin(context)) return;
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LinePostScreen())).then((_) => _load());
        },
        icon: const Icon(Icons.add),
        label: const Text('انشر خط'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
          const Text('كباتن عندهم خطوط يومية، وناس تدور توصيلة للدوام'),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'd', label: Text('🚗 كباتن')), ButtonSegment(value: 's', label: Text('🙋 يدورون توصيلة'))],
            selected: {_k},
            onSelectionChanged: (v) => setState(() => _k = v.first),
          ),
          const SizedBox(height: 8),
          areaDropdown(_area, (v) => setState(() => _area = v), label: 'من منطقة (الكل)'),
          if (_area.isNotEmpty) TextButton(onPressed: () => setState(() => _area = ''), child: const Text('كل المناطق')),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (l.isEmpty)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: Text('ماكو خطوط هنا بعد')))
          else
            for (final p in l)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${p['fa']} ← ${p['to']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 4),
                    Text('الذهاب ${p['hf'] ?? ''}${'${p['ht'] ?? ''}'.isEmpty ? '' : ' · العودة ${p['ht']}'}'),
                    Text([for (final d in (p['dy'] as List? ?? const [])) if (d is int && d >= 0 && d < 7) kDays[d]].join('، '), style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
                    if (p['k'] == 'd')
                      Text('${p['st'] ?? 0} مقاعد · ${(p['pr'] as num? ?? 0) > 0 ? money(p['pr'] as num) : 'السعر بالاتفاق'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Row(children: [
                      if (_phones['${p['id']}'] case final ph? when _phoneRe.hasMatch(ph)) ...[
                        FilledButton.icon(onPressed: () => openUrl('tel:$ph'), icon: const Icon(Icons.call), label: Text(ph, textDirection: TextDirection.ltr)),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(onPressed: () => openUrl(waLink(ph)), icon: const Icon(Icons.chat)),
                      ] else
                        OutlinedButton.icon(
                          onPressed: () => _phone(p),
                          icon: const Icon(Icons.phone_outlined),
                          label: Text('${p['sh']}' == '1' ? 'اعرض الرقم' : 'اطلب الرقم'),
                        ),
                      IconButton(
                        tooltip: 'راسل',
                        onPressed: () {
                          if (!needLogin(context)) Navigator.of(context).push(MaterialPageRoute(builder: (_) => lnChat('${p['id']}', '${p['fa']} ← ${p['to']}')));
                        },
                        icon: const Icon(Icons.chat_bubble_outline),
                      ),
                      const Spacer(),
                      if ((p['la'] as num? ?? 0) != 0)
                        IconButton(onPressed: () => openUrl('https://www.google.com/maps/search/?api=1&query=${p['la']},${p['lo']}'), icon: const Icon(Icons.map_outlined)),
                    ]),
                  ]),
                ),
              ),
        ]),
      ),
    );
  }
}

class LinePostScreen extends StatefulWidget {
  const LinePostScreen({super.key});
  @override
  State<LinePostScreen> createState() => _LinePostScreenState();
}

class _LinePostScreenState extends State<LinePostScreen> {
  String _k = 'd', _fa = '';
  final _to = TextEditingController(), _ph = TextEditingController(text: Api.myPhone), _st = TextEditingController(text: '4'), _pr = TextEditingController();
  TimeOfDay? _hf, _ht;
  final Set<int> _dy = {0, 1, 2, 3, 4};
  bool _sh = false, _busy = false;
  double? _la, _lo;

  String _fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _send() async {
    if (_fa.isEmpty) return snack(context, 'اختار منطقتك');
    if (_to.text.trim().length < 2) return snack(context, 'اكتب لوين تداوم');
    if (_hf == null) return snack(context, 'حدد ساعة الذهاب');
    if (_dy.isEmpty) return snack(context, 'اختار يوم واحد على الأقل');
    if (!_phoneRe.hasMatch(_ph.text.trim())) return snack(context, 'اكتب رقم تواصل صحيح (07XXXXXXXXX)');
    if (_la == null) return snack(context, 'حدد موقع نقطة الالتقاء');
    var st = 0, pr = 0;
    if (_k == 'd') {
      st = int.tryParse(_st.text.trim()) ?? 0;
      if (st < 1 || st > 8) return snack(context, 'عدد المقاعد من 1 إلى 8');
      pr = int.tryParse(_pr.text.trim().isEmpty ? '0' : _pr.text.trim()) ?? -1;
      if (pr < 0 || pr > 1000000) return snack(context, 'السعر من 0 إلى 1000000');
    }
    setState(() => _busy = true);
    try {
      await sb.rpc('ln_save', params: {
        'p': {
          'id': null, 'k': _k, 'fa': _fa, 'to': _to.text.trim(), 'hf': _fmt(_hf!), 'ht': _ht == null ? '' : _fmt(_ht!), 'dy': (_dy.toList()..sort()),
          'st': st, 'pr': pr, 'sh': _sh ? 1 : 0, 'ph': _ph.text.trim(), 'la': _la, 'lo': _lo,
        }
      });
      if (mounted) {
        snack(context, 'تم النشر');
        Navigator.of(context).pop();
      }
      return;
    } catch (e) {
      if (mounted) snack(context, rpcErr(e, const {'limit': 'تكدر تنشر 3 إعلانات بالحد الأقصى', 'bad_loc': 'حدد نقطة الالتقاء', 'bad_phone': 'رقم التواصل غير صحيح'}, 'صار خطأ، جرب مرة ثانية'));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('انشر خط')),
        body: AbsorbPointer(
          absorbing: _busy,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'd', label: Text('🚗 آني كابتن')), ButtonSegment(value: 's', label: Text('🙋 أدور توصيلة'))],
              selected: {_k},
              onSelectionChanged: (v) => setState(() => _k = v.first),
            ),
            const SizedBox(height: 12),
            areaDropdown(_fa, (v) => setState(() => _fa = v), label: 'منطقتك'),
            const SizedBox(height: 10),
            TextField(controller: _to, decoration: const InputDecoration(labelText: 'لوين تداوم؟', hintText: 'الجامعة، المستشفى...')),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final t = await showTimePicker(context: context, initialTime: _hf ?? const TimeOfDay(hour: 7, minute: 30));
                    if (t != null) setState(() => _hf = t);
                  },
                  child: Text(_hf == null ? 'ساعة الذهاب' : 'الذهاب ${_fmt(_hf!)}'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final t = await showTimePicker(context: context, initialTime: _ht ?? const TimeOfDay(hour: 14, minute: 0));
                    setState(() => _ht = t);
                  },
                  child: Text(_ht == null ? 'العودة (اختياري)' : 'العودة ${_fmt(_ht!)}'),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 6, children: [
              for (var d = 0; d < 7; d++)
                FilterChip(label: Text(kDays[d]), selected: _dy.contains(d), onSelected: (v) => setState(() => v ? _dy.add(d) : _dy.remove(d))),
            ]),
            if (_k == 'd') ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextField(controller: _st, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'المقاعد'))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: _pr, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر الشهري (اختياري)'))),
              ]),
            ],
            const SizedBox(height: 10),
            TextField(controller: _ph, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رقم التواصل')),
            SwitchListTile(
              value: _sh,
              onChanged: (v) => setState(() => _sh = v),
              title: const Text('خلّي رقمي ظاهر للكل'),
              subtitle: const Text('إذا طفيته، الناس تطلب رقمك وانت توافق'),
              contentPadding: EdgeInsets.zero,
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final p = await pickPoint(context);
                if (p != null) setState(() {
                  _la = p.$1;
                  _lo = p.$2;
                });
              },
              icon: const Icon(Icons.my_location),
              label: Text(_la == null ? 'حدد نقطة الالتقاء على الخريطة' : 'تم تحديد نقطة الالتقاء ✓'),
            ),
          ]),
        ),
        bottomNavigationBar: _Bottom('انشر', _busy, _send),
      );
}

// ======================= 24 hours places

class Places24Screen extends StatefulWidget {
  const Places24Screen({super.key});
  @override
  State<Places24Screen> createState() => _Places24ScreenState();
}

class _Places24ScreenState extends State<Places24Screen> {
  List<Map<String, dynamic>> _l = [];
  bool _loading = true;
  String _c = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await sb.from('m24_places').select('data');
      _l = [for (final x in r) Map<String, dynamic>.from(x['data'] as Map)].where((p) => '${p['ok']}' == '1' && '${p['hd']}' != '1').toList();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = _l.where((p) => _c.isEmpty || p['c'] == _c).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('24 ساعة')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('صيدليات ومطاعم ومحطات تشتغل على مدار الساعة'),
          const SizedBox(height: 8),
          chips({'': 'الكل', ...kPlaceCats}, _c, (v) => setState(() => _c = v)),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (l.isEmpty)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: Text('ماكو أماكن هنا بعد')))
          else
            for (final p in l)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                clipBehavior: Clip.antiAlias,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if ((p['im'] as List? ?? const []).isNotEmpty) SizedBox(height: 150, child: Img('${(p['im'] as List).first}')),
                  ListTile(
                    title: Text('${p['n'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text([kPlaceCats[p['c']] ?? '', if ('${p['dv']}' == '1') 'عدهم توصيل'].where((e) => e.isNotEmpty).join(' · ')),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Wrap(spacing: 8, children: [
                      if (_phoneRe.hasMatch('${p['ph']}')) FilledButton.icon(onPressed: () => openUrl('tel:${p['ph']}'), icon: const Icon(Icons.call), label: const Text('اتصال')),
                      if (_phoneRe.hasMatch('${p['wa']}')) OutlinedButton.icon(onPressed: () => openUrl(waLink('${p['wa']}')), icon: const Icon(Icons.chat), label: const Text('واتساب')),
                      if ((p['la'] as num? ?? 0) != 0)
                        OutlinedButton.icon(
                          onPressed: () => openUrl('https://www.google.com/maps/dir/?api=1&destination=${p['la']},${p['lo']}'),
                          icon: const Icon(Icons.directions),
                          label: const Text('الطريق'),
                        ),
                    ]),
                  ),
                ]),
              ),
        ]),
      ),
    );
  }
}

// ======================= delivery

class DeliveryScreen extends StatefulWidget {
  const DeliveryScreen({super.key});
  @override
  State<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  List<Map<String, dynamic>> _l = [];
  bool _loading = true;
  String _k = 'water', _area = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await sb.from('dlv_providers').select('data');
      _l = [for (final x in r) Map<String, dynamic>.from(x['data'] as Map)].where((p) => '${p['ok']}' == '1').toList();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = _l
        .where((p) => (p['ks'] as List? ?? const []).contains(_k) && (_area.isEmpty || (p['ar'] as List? ?? const []).contains(_area)))
        .toList()
      ..sort((a, b) => ('${b['on']}' == '1' ? 1 : 0).compareTo('${a['on']}' == '1' ? 1 : 0));
    return Scaffold(
      appBar: AppBar(title: const Text('التوصيل'), actions: [
        TextButton(
          onPressed: () {
            if (!needLogin(context)) Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyOrdersScreen()));
          },
          child: const Text('طلباتي'),
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          chips(kDlvKinds, _k, (v) => setState(() => _k = v)),
          const SizedBox(height: 10),
          areaDropdown(_area, (v) => setState(() => _area = v), label: 'منطقتك'),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (l.isEmpty)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: Text('ماكو مزودين لهذا الطلب بمنطقتك بعد')))
          else
            for (final p in l)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text('${p['n']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text([
                    '${p['on']}' == '1' || '${p['h24']}' == '1' ? 'متاح هسه' : 'مغلق هسه',
                    if ((p['fee'] as num? ?? 0) > 0) 'التوصيل ${money(p['fee'] as num)}' else 'توصيل مجاني',
                  ].join(' · ')),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProviderScreen(p: p, kind: _k, area: _area))),
                ),
              ),
        ]),
      ),
    );
  }
}

class ProviderScreen extends StatefulWidget {
  final Map<String, dynamic> p;
  final String kind, area;
  const ProviderScreen({super.key, required this.p, required this.kind, required this.area});
  @override
  State<ProviderScreen> createState() => _ProviderScreenState();
}

class _ProviderScreenState extends State<ProviderScreen> {
  final Map<int, int> _q = {}; // product index -> quantity
  final _name = TextEditingController(), _ph = TextEditingController(text: Api.myPhone), _ph2 = TextEditingController(), _note = TextEditingController();
  late String _area = widget.area;
  double? _la, _lo;
  bool _busy = false;
  final String _cid = DateTime.now().microsecondsSinceEpoch.toRadixString(36).padRight(36, '0');

  List<Map<String, dynamic>> get _items => [
        for (final x in (widget.p['pr'] as List? ?? const [])) x is Map ? Map<String, dynamic>.from(x) : <String, dynamic>{'off': 1}
      ];

  static const _errs = {
    'item_unavailable': 'في منتج نافد بطلبك، حدّث الصفحة وجرب مرة ثانية', 'login_required': 'سجّل دخولك حتى تطلب', 'self_order': 'ما تكدر تطلب من نفسك',
    'closed': 'المزود مغلق هسه', 'area': 'المزود ما يوصل لمنطقتك', 'rate': 'طلبات كثيرة، انتظر شوية',
  };

  Future<void> _order() async {
    final sel = [for (final e in _q.entries) if (e.value > 0) {'i': e.key, 'q': e.value}];
    if (sel.isEmpty) return snack(context, 'اختار شي من القائمة');
    if (_area.isEmpty) return snack(context, 'اختار منطقتك');
    final gr = widget.kind == 'groc';
    if (!gr) {
      if (_name.text.trim().length < 2) return snack(context, 'اكتب اسمك');
      if (!_phoneRe.hasMatch(_ph.text.trim())) return snack(context, 'اكتب رقمك بشكل صحيح (07XXXXXXXXX)');
      if (_ph2.text.trim().isNotEmpty && !_phoneRe.hasMatch(_ph2.text.trim())) return snack(context, 'الرقم الثاني غير صحيح');
      if (_la == null) return snack(context, 'حدد موقعك الحالي');
    }
    setState(() => _busy = true);
    try {
      final a = kAreas.where((x) => x[0] == _area).firstOrNull;
      await sb.rpc('dlv_order', params: {
        'p_prov': widget.p['id'],
        'p_items': [for (final s in sel) {'i': s['i'], 'q': s['q']}],
        'p_area': _area,
        'p_note': _note.text.trim(),
        'p_la': gr ? (a == null ? null : a[1]) : _la,
        'p_lo': gr ? (a == null ? null : a[2]) : _lo,
        'p_cid': _cid,
        if (!gr) ...{'p_name': _name.text.trim(), 'p_ph': _ph.text.trim(), 'p_ph2': _ph2.text.trim()},
      });
      if (mounted) {
        snack(context, '✅ وصل طلبك للمزود');
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const MyOrdersScreen()));
      }
      return;
    } catch (e) {
      if (mounted) snack(context, rpcErr(e, _errs, 'تعذر إرسال الطلب، تأكد من الإنترنت'));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items, gr = widget.kind == 'groc';
    final fee = widget.p['fee'] as num? ?? 0;
    num total = fee;
    _q.forEach((i, q) => total += (i < items.length ? items[i]['p'] as num? ?? 0 : 0) * q);
    return Scaffold(
      appBar: AppBar(title: Text('${widget.p['n']}')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          for (var i = 0; i < items.length; i++)
            if ('${items[i]['off']}' != '1') Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: '${items[i]['img']}'.startsWith('http') ? ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 48, height: 48, child: Img('${items[i]['img']}'))) : null,
                title: Text('${items[i]['n']}'),
                subtitle: Text('${money(items[i]['p'] as num? ?? 0)} / ${items[i]['u'] ?? ''}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(onPressed: (_q[i] ?? 0) > 0 ? () => setState(() => _q[i] = (_q[i] ?? 0) - 1) : null, icon: const Icon(Icons.remove_circle_outline)),
                  Text('${_q[i] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  IconButton(onPressed: () => setState(() => _q[i] = (_q[i] ?? 0) + 1), icon: const Icon(Icons.add_circle_outline)),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          areaDropdown(_area, (v) => setState(() => _area = v), label: 'منطقتك'),
          if (!gr) ...[
            const SizedBox(height: 10),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسمك')),
            const SizedBox(height: 10),
            TextField(controller: _ph, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رقمك')),
            const SizedBox(height: 10),
            TextField(controller: _ph2, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رقم ثاني (اختياري)')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final p = await pickPoint(context);
                if (p != null) setState(() {
                  _la = p.$1;
                  _lo = p.$2;
                });
              },
              icon: const Icon(Icons.my_location),
              label: Text(_la == null ? 'حدد موقعي على الخريطة' : 'تم تحديد موقعك ✓'),
            ),
          ],
          const SizedBox(height: 10),
          TextField(controller: _note, maxLength: 200, decoration: const InputDecoration(hintText: 'ملاحظة للمزود (اختياري)')),
          Text('المجموع التقريبي: ${money(total)}${fee > 0 ? ' (مع التوصيل)' : ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
          const Text('السعر النهائي يحسبه السيرفر حسب قائمة المزود.', style: TextStyle(fontSize: 12)),
        ]),
      ),
      bottomNavigationBar: _Bottom('اطلب', _busy, _order),
    );
  }
}

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});
  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  List<Map<String, dynamic>> _l = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await sb.from('dlv_orders').select('data').eq('data->>u', Api.myPhone);
      _l = [for (final x in r) Map<String, dynamic>.from(x['data'] as Map)]..sort((a, b) => (b['ts'] as num? ?? 0).compareTo(a['ts'] as num? ?? 0));
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('طلباتي')),
        body: RefreshIndicator(
          onRefresh: _load,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(16), children: [
                  if (_l.isEmpty) const Padding(padding: EdgeInsets.all(40), child: Center(child: Text('ما عندك طلبات'))),
                  for (final o in _l)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text('${kDlvKinds[o['k']] ?? ''} · ${kDlvStatus[o['st']] ?? o['st']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text([for (final x in (o['it'] as List? ?? const [])) if (x is Map) '${x['n']} × ${x['q']}'].join('، ')),
                        trailing: o['st'] == 'new'
                            ? TextButton(
                                onPressed: () async {
                                  try {
                                    await sb.rpc('dlv_cancel', params: {'p_order': o['id']});
                                  } catch (_) {}
                                  _load();
                                },
                                child: const Text('إلغاء'),
                              )
                            : null,
                      ),
                    ),
                ]),
        ),
      );
}

// ======================= services and technicians

class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key});
  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  final Set<String> _ks = {};
  String _vh = '';
  final _addr = TextEditingController(), _ph = TextEditingController(text: Api.myPhone), _note = TextEditingController();
  double? _la, _lo;
  bool _busy = false;
  List<Map<String, dynamic>> _mine = [];

  bool get _needVh => _ks.contains('mv') || _ks.contains('rb');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!Api.signedIn) return;
    try {
      final r = await sb.from('svc').select('data').eq('data->>u', Api.myPhone);
      _mine = [for (final x in r) Map<String, dynamic>.from(x['data'] as Map)]..sort((a, b) => (b['ts'] as num? ?? 0).compareTo(a['ts'] as num? ?? 0));
      if (mounted) setState(() {});
    } catch (_) {}
  }

  String _rid() => '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${Object.hash(_addr.text, DateTime.now().microsecond).abs().toRadixString(36)}';

  Future<void> _send() async {
    if (needLogin(context)) return;
    if (_ks.isEmpty) return snack(context, 'اختار خدمة وحدة على الأقل');
    if (_needVh && _vh.isEmpty) return snack(context, 'اختار نوع السيارة المطلوبة');
    if (_la == null) return snack(context, 'حدّد موقعك');
    if (_addr.text.trim().isEmpty) return snack(context, 'اكتب العنوان');
    if (!_phoneRe.hasMatch(_ph.text.trim())) return snack(context, 'رقم الهاتف غير صحيح');
    setState(() => _busy = true);
    try {
      final id = _rid(), ks = _ks.toList();
      await sb.from('svc').insert({
        'id': id,
        'data': {
          'id': id, 'u': Api.myPhone, 't': ks.first, 'ks': ks, 'la': _la, 'lo': _lo, 'addr': _addr.text.trim(), 'ph': _ph.text.trim(),
          'note': _note.text.trim(), if (_needVh) 'vh': _vh, 'md': [], 'st': 'new', 'ts': DateTime.now().millisecondsSinceEpoch,
        }
      });
      if (mounted) {
        snack(context, 'وصل طلبك. نبحث لك عن أقرب فني، وراح يوصلك إشعار لما يقبل');
        setState(() {
          _ks.clear();
          _note.clear();
        });
      }
      await _load();
    } catch (_) {
      if (mounted) snack(context, 'تعذر إرسال الطلب، تأكد من الإنترنت');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الخدمات والفنيين')),
        body: RefreshIndicator(
          onRefresh: _load,
          child: AbsorbPointer(
            absorbing: _busy,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (_mine.isNotEmpty) ...[
                const Text('طلباتي', style: TextStyle(fontWeight: FontWeight.w800)),
                for (final x in _mine.take(5)) ...[
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: ListTile(
                      title: Text([for (final k in (x['ks'] as List? ?? [x['t']])) kServices['$k'] ?? ''].join('، ')),
                      subtitle: Text(['${kSvStatus[x['st']] ?? x['st']}', if ('${x['tn'] ?? ''}'.isNotEmpty) 'الفني: ${x['tn']}'].join(' · ')),
                      trailing: _phoneRe.hasMatch('${x['tp']}') ? IconButton(onPressed: () => openUrl('tel:${x['tp']}'), icon: const Icon(Icons.call)) : null,
                    ),
                  ),
                  if ('${x['tech'] ?? ''}'.isNotEmpty && x['st'] != 'cx')
                    Wrap(spacing: 6, children: [
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => svChat('${x['id']}', '${x['tn'] ?? ''}'))),
                        icon: const Icon(Icons.chat_bubble_outline),
                        label: const Text('راسل الفني'),
                      ),
                      if (x['st'] == 'prog')
                        OutlinedButton.icon(
                          onPressed: () async {
                            final r = await sb.rpc('sv_loc_get', params: {'p_sid': x['id']});
                            if (r is Map && r['la'] != null) {
                              openUrl('https://www.google.com/maps/search/?api=1&query=${r['la']},${r['lo']}');
                            } else if (context.mounted) {
                              snack(context, 'موقع الفني مو متاح هسه');
                            }
                          },
                          icon: const Icon(Icons.location_on_outlined),
                          label: const Text('وين الفني؟'),
                        ),
                      if (x['st'] == 'done' && x['rt'] == null)
                        for (var n = 1; n <= 5; n++)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              try {
                                final ok = await sb.rpc('sv_rate', params: {'p_sid': x['id'], 'p_stars': n, 'p_note': ''});
                                if (context.mounted) snack(context, ok == true ? 'شكراً لتقييمك' : 'الطلب مقيَّم من قبل');
                              } catch (_) {}
                              _load();
                            },
                            icon: const Icon(Icons.star_border, color: kYellow),
                          ),
                      if (x['rt'] != null) Text('تقييمك: ${'★' * ((x['rt'] as num?)?.toInt() ?? 0)}', style: const TextStyle(color: kYellow)),
                    ]),
                ],
                const Divider(height: 28),
              ],
              const Text('شنو تحتاج؟', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 4, children: [
                for (final e in kServices.entries)
                  FilterChip(label: Text(e.value), selected: _ks.contains(e.key), onSelected: (v) => setState(() => v ? _ks.add(e.key) : _ks.remove(e.key))),
              ]),
              if (_needVh) ...[const SizedBox(height: 10), const Text('نوع السيارة'), chips(kVehicles, _vh, (v) => setState(() => _vh = v))],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final p = await pickPoint(context);
                  if (p != null) setState(() {
                  _la = p.$1;
                  _lo = p.$2;
                });
                },
                icon: const Icon(Icons.my_location),
                label: Text(_la == null ? 'حدد موقعي على الخريطة' : 'تم تحديد موقعك ✓'),
              ),
              const SizedBox(height: 10),
              TextField(controller: _addr, decoration: const InputDecoration(labelText: 'العنوان', hintText: 'المنطقة، أقرب نقطة دالة')),
              const SizedBox(height: 10),
              TextField(controller: _ph, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
              const SizedBox(height: 10),
              TextField(controller: _note, maxLines: 3, decoration: const InputDecoration(hintText: 'اشرح المشكلة (اختياري)')),
              const SizedBox(height: 6),
              const Text('الطلب يروح لأقرب فني متاح، ويوصلك إشعار لما يقبل.', style: TextStyle(fontSize: 12)),
            ]),
          ),
        ),
        bottomNavigationBar: _Bottom('اطلب فني', _busy, _send),
      );
}

// ======================= housing requests (wants)

const kWhen = {'now': 'هسة', 'month': 'خلال شهر', 'later': 'بعد أكثر من شهر'};

class WantsScreen extends StatefulWidget {
  const WantsScreen({super.key});
  @override
  State<WantsScreen> createState() => _WantsScreenState();
}

class _WantsScreenState extends State<WantsScreen> {
  List<Map<String, dynamic>> _mine = [];
  bool _loading = true, _busy = false;
  final Set<String> _ty = {}, _cs = {};
  String _wh = 'now', _g = 'كركوك';
  int _rm = 0;
  final _max = TextEditingController(), _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (Api.signedIn) {
      try {
        final r = await sb.from('wants').select('data').eq('data->>u', Api.myPhone);
        _mine = [for (final x in r) Map<String, dynamic>.from(x['data'] as Map)]..sort((a, b) => (b['ts'] as num? ?? 0).compareTo(a['ts'] as num? ?? 0));
      } catch (_) {}
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _send() async {
    if (needLogin(context)) return;
    if (_mine.where((w) => '${w['rj']}' != '1').length >= 2) return snack(context, 'عندك طلبين فعّالين. احذف واحد حتى تضيف جديد');
    if (_ty.isEmpty) return snack(context, 'اختار نوع العقار');
    final mx = _max.text.trim();
    if (mx.isNotEmpty && int.tryParse(mx) == null) return snack(context, 'اكتب الميزانية أرقام بس');
    setState(() => _busy = true);
    try {
      final id = '${DateTime.now().millisecondsSinceEpoch}', ty = _ty.toList();
      await sb.from('wants').insert({
        'id': id,
        'data': {
          'id': id, 'u': Api.myPhone, 'ts': int.parse(id), 'ok': 0, 'pd': 1, 'rj': 0, 'rr': '', 'src': 'play',
          'g': _g, 'cs': _cs.toList(), 't': ty.first, 'ty': ty, 'max': mx.isEmpty ? '' : int.parse(mx), 'rm': _rm == 0 ? '' : _rm,
          'wh': _wh, 'note': _note.text.trim(), 'ph': <String>[], 'bg': '',
        }
      });
      if (mounted) {
        snack(context, 'وصل طلبك وراح يتراجع، وبعدها المكاتب تتواصل وياك');
        _ty.clear();
        _cs.clear();
        _note.clear();
        _max.clear();
      }
      await _load();
    } catch (_) {
      if (mounted) snack(context, 'تعذر إرسال الطلب، تأكد من الإنترنت');
    }
    if (mounted) setState(() => _busy = false);
  }

  String _state(Map<String, dynamic> w) => '${w['rj']}' == '1' ? 'مرفوض ${w['rr'] ?? ''}' : '${w['ok']}' == '1' ? 'منشور، المكاتب تشوفه' : 'بانتظار المراجعة';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('طلبات السكن')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : AbsorbPointer(
                absorbing: _busy,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  const Text('اكتب شنو تدور عليه، والمكاتب اللي عدهم شي يناسبك يتواصلون وياك'),
                  if (_mine.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text('طلباتي', style: TextStyle(fontWeight: FontWeight.w800)),
                    for (final w in _mine)
                      Card(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        child: ListTile(
                          title: Text([for (final t in (w['ty'] as List? ?? [w['t']])) kTypeNames['$t'] ?? '$t'].join('، ')),
                          subtitle: Text([_state(w), if ((w['cs'] as List? ?? const []).isNotEmpty) (w['cs'] as List).join('، ')].join(' · ')),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              try {
                                await sb.from('wants').delete().eq('id', '${w['id']}');
                              } catch (_) {}
                              _load();
                            },
                          ),
                        ),
                      ),
                    const Divider(height: 28),
                  ],
                  const SizedBox(height: 8),
                  const Text('نوع العقار'),
                  Wrap(spacing: 6, children: [
                    for (final t in const ['apt', 'annex', 'house', 'shop', 'store', 'farm'])
                      FilterChip(label: Text(kTypeNames[t] ?? t), selected: _ty.contains(t), onSelected: (v) => setState(() => v ? _ty.add(t) : _ty.remove(t))),
                  ]),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _g,
                    decoration: const InputDecoration(labelText: 'المحافظة'),
                    items: [for (final g in kGovs.keys) DropdownMenuItem(value: g, child: Text(g))],
                    onChanged: (v) => setState(() => _g = v ?? _g),
                  ),
                  if (_g == 'كركوك') ...[
                    const SizedBox(height: 10),
                    Text('المناطق (لحد 5) ${_cs.isEmpty ? '' : '· ${_cs.length}'}'),
                    Wrap(spacing: 4, children: [
                      for (final a in kAreas)
                        FilterChip(
                          label: Text(a[0] as String),
                          selected: _cs.contains(a[0]),
                          onSelected: (v) => setState(() => v ? (_cs.length < 5 ? _cs.add(a[0] as String) : null) : _cs.remove(a[0])),
                        ),
                    ]),
                  ],
                  const SizedBox(height: 10),
                  TextField(controller: _max, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'الميزانية القصوى بالدينار (اختياري)')),
                  const SizedBox(height: 10),
                  const Text('عدد الغرف'),
                  chips({for (var n = 0; n <= 5; n++) '$n': n == 0 ? 'مو مهم' : n == 5 ? '5+' : '$n'}, '$_rm', (v) => setState(() => _rm = int.parse(v))),
                  const SizedBox(height: 10),
                  const Text('متى تحتاجه؟'),
                  chips(kWhen, _wh, (v) => setState(() => _wh = v)),
                  const SizedBox(height: 10),
                  TextField(controller: _note, maxLength: 200, maxLines: 3, decoration: const InputDecoration(hintText: 'ملاحظة (اختياري)')),
                ]),
              ),
        bottomNavigationBar: _Bottom('أرسل الطلب', _busy, _send),
      );
}

class LinesMineScreen extends StatefulWidget {
  const LinesMineScreen({super.key});
  @override
  State<LinesMineScreen> createState() => _LinesMineScreenState();
}

class _LinesMineScreenState extends State<LinesMineScreen> {
  List<Map<String, dynamic>> _mine = [], _inc = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _list(dynamic r) => [for (final x in (r as List? ?? const [])) if (x is Map) Map<String, dynamic>.from(x)];

  Future<void> _load() async {
    try {
      _mine = _list(await sb.rpc('ln_mine'))..sort((a, b) => (b['ts'] as num? ?? 0).compareTo(a['ts'] as num? ?? 0));
      _inc = _list(await sb.rpc('ln_inbox')).where((r) => r['role'] == 'in' && r['st'] == 'w').toList();
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _do(String rpc, Map<String, dynamic> p, String ok) async {
    try {
      await sb.rpc(rpc, params: p);
      if (mounted) snack(context, ok);
    } catch (_) {
      if (mounted) snack(context, 'صار خطأ، جرب مرة ثانية');
    }
    _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('خطوطي')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  for (final r in _inc)
                    Card(
                      color: kYellow.withValues(alpha: .15),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('🔔 كابتن يطلب رقمك لإعلانك', style: TextStyle(fontWeight: FontWeight.w800)),
                          Row(children: [
                            FilledButton(onPressed: () => _do('ln_answer', {'p_req': r['id'], 'p_yes': true}, 'تم، يكدر يشوف رقمك'), child: const Text('أوافق')),
                            const SizedBox(width: 8),
                            OutlinedButton(onPressed: () => _do('ln_answer', {'p_req': r['id'], 'p_yes': false}, 'تم الرفض'), child: const Text('ارفض')),
                          ]),
                        ]),
                      ),
                    ),
                  if (_mine.isEmpty) const Padding(padding: EdgeInsets.all(40), child: Center(child: Text('ما نشرت أي خط بعد'))),
                  for (final p in _mine)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${p['fa']} ← ${p['to']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          Text('${p['rj']}' == '1'
                              ? '⛔ موقوف ${p['rr'] ?? ''}'
                              : '${p['ok']}' == '1'
                                  ? ((p['ex'] as num? ?? 0) > DateTime.now().millisecondsSinceEpoch ? '✅ منشور' : '⏳ منتهي، جدّده')
                                  : '⏳ بانتظار الموافقة'),
                          Row(children: [
                            TextButton(onPressed: () => _do('ln_renew', {'p_id': p['id']}, 'تم التجديد 10 أيام'), child: const Text('تجديد')),
                            TextButton(onPressed: () => _do('ln_del', {'p_id': p['id']}, 'تم الحذف'), child: const Text('حذف')),
                          ]),
                        ]),
                      ),
                    ),
                ]),
              ),
      );
}

// ======================= RPC-backed chats (technician and lines)

class RpcChatScreen extends StatefulWidget {
  final String title;
  final Future<List<Map<String, dynamic>>> Function() load;
  final Future<String?> Function(String t) send; // returns an error text
  const RpcChatScreen({super.key, required this.title, required this.load, required this.send});
  @override
  State<RpcChatScreen> createState() => _RpcChatScreenState();
}

class _RpcChatScreenState extends State<RpcChatScreen> {
  List<Map<String, dynamic>> _l = [];
  final _c = TextEditingController();
  Timer? _t;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 8), (_) => _load());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await widget.load();
      if (mounted) setState(() => _l = l..sort((a, b) => (a['ts'] as num? ?? 0).compareTo(b['ts'] as num? ?? 0)));
    } catch (_) {}
  }

  Future<void> _send() async {
    final t = _c.text.trim();
    if (t.isEmpty || _busy) return;
    setState(() => _busy = true);
    final e = await widget.send(t);
    if (!mounted) return;
    setState(() => _busy = false);
    if (e != null) return snack(context, e);
    _c.clear();
    _load();
  }

  bool _mine(Map<String, dynamic> m) => m['me'] == true || m['f'] == Api.myPhone;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Column(children: [
          Expanded(
            child: _l.isEmpty
                ? const Center(child: Text('ابدأ المحادثة'))
                : ListView(reverse: true, padding: const EdgeInsets.all(12), children: [
                    for (final m in _l.reversed)
                      Align(
                        alignment: _mine(m) ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          constraints: const BoxConstraints(maxWidth: 300),
                          decoration: BoxDecoration(color: _mine(m) ? kYellow : Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
                          child: Text('${m['t'] ?? ''}', style: TextStyle(color: _mine(m) ? kBlack : null)),
                        ),
                      ),
                  ]),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                Expanded(child: TextField(controller: _c, minLines: 1, maxLines: 4, decoration: const InputDecoration(hintText: 'اكتب رسالة'))),
                IconButton.filled(onPressed: _busy ? null : _send, icon: const Icon(Icons.send)),
              ]),
            ),
          ),
        ]),
      );
}

List<Map<String, dynamic>> rows(dynamic r) => [for (final x in (r as List? ?? const [])) if (x is Map) Map<String, dynamic>.from(x)];

Widget svChat(String sid, String name) => RpcChatScreen(
      title: name.isEmpty ? 'الفني' : name,
      load: () async => rows(await sb.rpc('sv_msgs', params: {'p_sid': sid, 'p_since': 0})),
      send: (t) async {
        try {
          final d = await sb.rpc('sv_msg', params: {'p_sid': sid, 'p_t': t});
          if (d is Map && d['ok'] == true) return null;
          return d is Map && d['err'] == 'closed' ? 'المحادثة غير متاحة لهذا الطلب' : d is Map && d['err'] == 'rate' ? 'مهلاً، رسائل كثيرة' : 'تعذر إرسال الرسالة';
        } catch (_) {
          return 'تعذر إرسال الرسالة';
        }
      },
    );

Widget lnChat(String post, String title) {
  var th = '';
  return RpcChatScreen(
    title: title,
    load: () async => rows(await sb.rpc('ln_chat_get', params: {'p_th': th, 'p_post': th.isEmpty ? post : null})),
    send: (t) async {
      try {
        final r = await sb.rpc('ln_chat_send', params: {'p_post': post, 'p_th': th, 'p_t': t});
        if ('${r ?? ''}'.isNotEmpty) th = '$r';
        return null;
      } catch (e) {
        return rpcErr(e, const {'not_driver': 'لازم يكون عندك إعلان كابتن فعّال حتى تراسل', 'rate': 'رسائل هواية، انتظر شوية', 'own_post': 'هذا إعلانك', 'login': 'سجّل دخولك حتى تراسل'}, 'ما وصلت الرسالة، حاول مرة ثانية');
      }
    },
  );
}
