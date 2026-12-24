import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/i18n.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/models.dart';
import 'social_screens.dart' show Avatar;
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

/// The site's picker: grey rounded tiles with a big emoji and a label, 3 a row.
Widget emojiGrid(BuildContext context, Map<String, String> m, bool Function(String) isOn, void Function(String) tap) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return GridView.count(
    crossAxisCount: 3,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisSpacing: 10,
    crossAxisSpacing: 10,
    childAspectRatio: .95,
    children: [
      for (final e in m.entries)
        Builder(builder: (context) {
          final on = isOn(e.key), sp = e.value.indexOf(' ');
          return Material(
            color: on ? kYellow.withValues(alpha: .25) : (dark ? const Color(0xFF242424) : const Color(0xFFE6E9ED)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: on ? kYellow : Colors.transparent, width: 2)),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => tap(e.key),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(e.value.substring(0, sp), style: const TextStyle(fontSize: 30)),
                  const SizedBox(height: 6),
                  Text(e.value.substring(sp + 1).tr, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          );
        }),
    ],
  );
}

void snack(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m.tr)));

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
          child: FilledButton(onPressed: busy ? null : onTap, child: busy ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : Text(label.tr)),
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
      if (d['ok'] case true || 1) {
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
        appBar: AppBar(title: Text('أضف سيارة'.tr)),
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
              Expanded(child: TextField(controller: _mk, decoration: InputDecoration(labelText: 'الشركة'.tr, hintText: 'تويوتا'.tr))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _md, decoration: InputDecoration(labelText: 'الموديل'.tr, hintText: 'كامري'.tr))),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(controller: _yr, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'سنة الصنع'.tr))),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _km, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'العداد (كم)'.tr))),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(controller: _p, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: _cu == 'u' ? 'السعر (دولار)' : 'السعر (دينار)'))),
              SizedBox(width: 8),
              SegmentedButton<String>(
                segments: [ButtonSegment(value: 'i', label: Text('دينار'.tr)), ButtonSegment(value: 'u', label: Text('دولار'.tr))],
                selected: {_cu},
                onSelectionChanged: (v) => setState(() => _cu = v.first),
              ),
            ]),
            CheckboxListTile(value: _neg, onChanged: (v) => setState(() => _neg = v ?? false), title: Text('قابل للتفاوض'.tr), contentPadding: EdgeInsets.zero),
            Text('الوقود'.tr),
            chips(kFuel, _fu, (v) => setState(() => _fu = v)),
            const SizedBox(height: 8),
            Text('القير'.tr),
            chips(kGear, _gb, (v) => setState(() => _gb = v)),
            const SizedBox(height: 8),
            Text('الحالة'.tr),
            chips(kCarCond, _cd, (v) => setState(() => _cd = v)),
            const SizedBox(height: 8),
            Text('اللوحة'.tr),
            chips(kPlate, _pl, (v) => setState(() => _pl = v)),
            const SizedBox(height: 8),
            Text('المنشأ'.tr),
            chips({'': 'غير محدد', ...kOrigin}, _og, (v) => setState(() => _og = v)),
            const SizedBox(height: 10),
            TextField(controller: _cl, decoration: InputDecoration(labelText: 'اللون'.tr)),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _g,
              decoration: InputDecoration(labelText: 'المحافظة'.tr),
              items: [for (final g in kGovs.keys) DropdownMenuItem(value: g, child: Text(g))],
              onChanged: (v) => setState(() => _g = v ?? _g),
            ),
            if (_g == 'كركوك') ...[const SizedBox(height: 10), areaDropdown(_ar, (v) => setState(() => _ar = v))],
            const SizedBox(height: 10),
            TextField(controller: _d, maxLines: 4, decoration: InputDecoration(hintText: 'تفاصيل (اختياري)'.tr)),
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
        if (files.isNotEmpty) Text('اضغط مطولاً على الصورة حتى تشيلها'.tr, style: TextStyle(fontSize: 12)),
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
  String _ty = 'f', _wt = '', _g = 'كركوك', _ar = '', _theme = 'gold';
  double? _la, _lo;
  bool _busy = false;
  XFile? _cover;

  Future<void> _send() async {
    if (_t.text.trim().length < 3 || _d.text.trim().length < 10) return snack(context, 'اكتب المسمى والتفاصيل (10 أحرف على الأقل)');
    if (_cp.text.trim().isNotEmpty && !_phoneRe.hasMatch(_cp.text.trim())) return snack(context, 'رقم التواصل غير صحيح');
    setState(() => _busy = true);
    try {
      final o = {
        't': _t.text.trim(), 'co': _co.text.trim(), 'cat': _cat.text.trim(), 'g': _g, 'ar': _ar, 'ty': _ty, 'sal': _sal.text.trim(),
        'd': _d.text.trim(), 'cp': _cp.text.trim(), 'wt': _wt, if (_la != null) 'la': _la, if (_lo != null) 'lo': _lo,
      };
      final r = _cover == null && _theme == 'gold'
          ? await sb.rpc('jobs_add', params: {'p': o})
          : await sb.rpc('jobs_add_card', params: {
              'p': o,
              'p_theme': _theme,
              'p_cover': _cover == null ? '' : await Api.upload(await _cover!.readAsBytes(), 'jpg', 'image/jpeg'),
            });
      final d = r is Map ? r : const {};
      if (d['ok'] case true || 1) {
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
        appBar: AppBar(title: Text('انشر وظيفة'.tr)),
        body: AbsorbPointer(
          absorbing: _busy,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextField(controller: _t, decoration: InputDecoration(labelText: 'المسمى الوظيفي'.tr, hintText: 'محاسب، سائق، بائع...'.tr)),
            const SizedBox(height: 10),
            TextField(controller: _co, decoration: InputDecoration(labelText: 'اسم الجهة (اختياري)'.tr)),
            const SizedBox(height: 10),
            TextField(controller: _cat, decoration: InputDecoration(labelText: 'المجال (اختياري)'.tr)),
            const SizedBox(height: 10),
            Text('نوع المكان'.tr),
            chips({'': 'غير محدد', ...kWorkplace}, _wt, (v) => setState(() => _wt = v)),
            const SizedBox(height: 8),
            Text('نوع الدوام'.tr),
            chips(kJobType, _ty, (v) => setState(() => _ty = v)),
            const SizedBox(height: 10),
            TextField(controller: _sal, maxLength: 40, decoration: InputDecoration(labelText: 'الراتب (اختياري)'.tr)),
            DropdownButtonFormField<String>(
              initialValue: _g,
              decoration: InputDecoration(labelText: 'المحافظة'.tr),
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
            TextField(controller: _d, maxLines: 5, maxLength: 2000, decoration: InputDecoration(hintText: 'تفاصيل الوظيفة والمتطلبات'.tr)),
            TextField(controller: _cp, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: 'رقم للتواصل (اختياري)'.tr, hintText: '07XXXXXXXXX')),
            const SizedBox(height: 12),
            Text('تصميم بطاقة الوظيفة'.tr),
            chips(const {'gold': 'ذهبي', 'sea': 'بحري', 'plum': 'بنفسجي'}, _theme, (v) => setState(() => _theme = v)),
            OutlinedButton.icon(
              onPressed: () async {
                final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200, maxHeight: 675, imageQuality: 84);
                setState(() => _cover = f);
              },
              icon: const Icon(Icons.image_outlined),
              label: Text(_cover == null ? 'اختار صورة للبطاقة (اختياري)' : 'تم اختيار الصورة ✓ (اضغط للتغيير)'),
            ),
            Text('الصورة تظهر للكل. اختار صورة ما بيها معلومات خاصة.'.tr, style: TextStyle(fontSize: 12)),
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
  String _k = 'a', _area = '';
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
    final inArea = _l.where((p) => _area.isEmpty || p['fa'] == _area).toList();
    final l = inArea.where((p) => _k == 'a' || p['k'] == _k).toList();
    void post(String k) {
      if (needLogin(context)) return;
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => LinePostScreen(kind: k))).then((_) => _load());
    }

    return Scaffold(
      appBar: AppBar(title: Text('الخطوط'.tr), actions: [
        TextButton(
          onPressed: () {
            if (!needLogin(context)) Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LinesMineScreen())).then((_) => _load());
          },
          child: Text('خطوطي'.tr),
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
          Text('كباتن عندهم خطوط يومية، وناس تدور توصيلة للدوام'.tr),
          SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF121212), width: 1.5)),
            child: Row(children: [
              for (final e in [
                ('a', 'الكل', inArea.length),
                ('d', '🚗 كباتن', inArea.where((p) => p['k'] == 'd').length),
                ('s', '🙋 زبائن', inArea.where((p) => p['k'] == 's').length),
              ])
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() => _k = e.$1),
                    child: Container(
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: _k == e.$1 ? kYellow : null, borderRadius: BorderRadius.circular(14)),
                      child: Text('${e.$2.tr} (${e.$3})', style: TextStyle(fontWeight: FontWeight.w700, color: _k == e.$1 ? const Color(0xFF121212) : null)),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          areaDropdown(_area, (v) => setState(() => _area = v), label: 'كل المناطق'.tr),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: FilledButton(onPressed: () => post('s'), child: Text('🙋 ${'أدوّر على كابتن'.tr}'))),
            const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: () => post('d'), child: Text('🚗 ${'أنا كابتن'.tr}'))),
          ]),
          TextButton(
            onPressed: () {
              if (!needLogin(context)) Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LinesMineScreen())).then((_) => _load());
            },
            child: Text('${'خطوطي'.tr} ›', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF7A6200), fontSize: 16)),
          ),
          if (_area.isNotEmpty) TextButton(onPressed: () => setState(() => _area = ''), child: Text('كل المناطق'.tr)),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (l.isEmpty)
            Padding(padding: EdgeInsets.all(40), child: Center(child: Text('ماكو خطوط هنا بعد'.tr)))
          else
            for (final p in l)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(color: p['k'] == 'd' ? kYellow : const Color(0xFF4FA3F7), borderRadius: BorderRadius.circular(999)),
                        child: Text((p['k'] == 'd' ? '🚗 كابتن' : '🙋 يدور على كابتن').tr,
                            style: TextStyle(fontWeight: FontWeight.w800, color: p['k'] == 'd' ? const Color(0xFF121212) : Colors.white)),
                      ),
                      const Spacer(),
                      Text('🕒 ${'الساعة'.tr}: ${p['hf'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      const Icon(Icons.circle, size: 14, color: Color(0xFF7A6200)),
                      const SizedBox(width: 8),
                      Text('${'من'.tr}: ', style: TextStyle(color: Theme.of(context).hintColor)),
                      Text('${p['fa']}', style: GoogleFonts.notoKufiArabic(fontWeight: FontWeight.w800, fontSize: 17)),
                    ]),
                    Padding(padding: const EdgeInsetsDirectional.only(start: 6), child: Container(width: 2, height: 14, color: Theme.of(context).hintColor)),
                    Row(children: [
                      const Icon(Icons.circle, size: 14, color: Color(0xFF22C55E)),
                      const SizedBox(width: 8),
                      Text('${'إلى'.tr}: ', style: TextStyle(color: Theme.of(context).hintColor)),
                      Text('${p['to']}', style: GoogleFonts.notoKufiArabic(fontWeight: FontWeight.w800, fontSize: 17)),
                    ]),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final t in [
                        if ('${p['ht'] ?? ''}'.isNotEmpty) '${'يرجع'.tr} ${p['ht']}',
                        '📅 ${[for (final d in (p['dy'] as List? ?? const [])) if (d is int && d >= 0 && d < 7) kDays[d].tr].join('، ')}',
                        if (p['k'] == 'd') '💺 ${'فاضي'.tr} ${p['st'] ?? 0} ${'مقاعد'.tr}',
                        if (p['k'] == 'd') '💰 ${(p['pr'] as num? ?? 0) > 0 ? money(p['pr'] as num) : 'السعر بالاتفاق'.tr}',
                      ])
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2A2A2A) : const Color(0xFFECEDEF), borderRadius: BorderRadius.circular(999)),
                          child: Text(t),
                        ),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      if (_phones['${p['id']}'] case final ph? when _phoneRe.hasMatch(ph)) ...[
                        Expanded(child: FilledButton.icon(onPressed: () => openUrl('tel:$ph'), icon: const Icon(Icons.call_outlined), label: Text('اتصل'.tr))),
                        const SizedBox(width: 8),
                        Expanded(child: FilledButton.icon(onPressed: () => openUrl(waLink(ph)), icon: const Icon(Icons.chat), label: Text('واتساب'.tr))),
                      ] else
                        FilledButton.icon(
                          onPressed: () => _phone(p),
                          icon: const Icon(Icons.phone_outlined),
                          label: Text(('${p['sh']}' == '1' ? 'اعرض الرقم' : 'اطلب الرقم').tr),
                        ),
                      IconButton(
                        tooltip: 'راسل'.tr,
                        onPressed: () {
                          if (!needLogin(context)) Navigator.of(context).push(MaterialPageRoute(builder: (_) => lnChat('${p['id']}', '${p['fa']} ← ${p['to']}')));
                        },
                        icon: const Icon(Icons.chat_bubble_outline),
                      ),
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
  final String kind;
  const LinePostScreen({super.key, this.kind = 'd'});
  @override
  State<LinePostScreen> createState() => _LinePostScreenState();
}

class _LinePostScreenState extends State<LinePostScreen> {
  late String _k = widget.kind;
  String _fa = '';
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
        appBar: AppBar(title: Text('انشر خط'.tr)),
        body: AbsorbPointer(
          absorbing: _busy,
          child: ListView(padding: EdgeInsets.all(16), children: [
            SegmentedButton<String>(
              segments: [ButtonSegment(value: 'd', label: Text('🚗 آني كابتن'.tr)), ButtonSegment(value: 's', label: Text('🙋 أدور توصيلة'.tr))],
              selected: {_k},
              onSelectionChanged: (v) => setState(() => _k = v.first),
            ),
            const SizedBox(height: 12),
            areaDropdown(_fa, (v) => setState(() => _fa = v), label: 'منطقتك'.tr),
            const SizedBox(height: 10),
            TextField(controller: _to, decoration: InputDecoration(labelText: 'لوين تداوم؟'.tr, hintText: 'الجامعة، المستشفى...'.tr)),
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
                Expanded(child: TextField(controller: _st, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'المقاعد'.tr))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: _pr, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'السعر الشهري (اختياري)'.tr))),
              ]),
            ],
            const SizedBox(height: 10),
            TextField(controller: _ph, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: 'رقم التواصل'.tr)),
            SwitchListTile(
              value: _sh,
              onChanged: (v) => setState(() => _sh = v),
              title: Text('خلّي رقمي ظاهر للكل'.tr),
              subtitle: Text('إذا طفيته، الناس تطلب رقمك وانت توافق'.tr),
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
      appBar: AppBar(title: Text('24 ساعة'.tr), actions: [
        TextButton(
          onPressed: () {
            if (!needLogin(context)) Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlaceAddScreen())).then((_) => _load());
          },
          child: Text('أضف مكانك'.tr),
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text('صيدليات ومطاعم ومحطات تشتغل على مدار الساعة'.tr),
          const SizedBox(height: 8),
          chips({'': 'الكل', ...kPlaceCats}, _c, (v) => setState(() => _c = v)),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (l.isEmpty)
            const EmptyState(icon: Icons.place_outlined, color: Color(0xFFF5B800), title: 'ما أضفت أي مكان بعد', sub: 'أضف مكانك اللي يشتغل 24 ساعة حتى يطلع للناس على الخريطة')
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
                      if (_phoneRe.hasMatch('${p['ph']}')) FilledButton.icon(onPressed: () => openUrl('tel:${p['ph']}'), icon: const Icon(Icons.call), label: Text('اتصال'.tr)),
                      if (_phoneRe.hasMatch('${p['wa']}')) OutlinedButton.icon(onPressed: () => openUrl(waLink('${p['wa']}')), icon: const Icon(Icons.chat), label: Text('واتساب'.tr)),
                      if ((p['la'] as num? ?? 0) != 0)
                        OutlinedButton.icon(
                          onPressed: () => openUrl('https://www.google.com/maps/dir/?api=1&destination=${p['la']},${p['lo']}'),
                          icon: const Icon(Icons.directions),
                          label: Text('الطريق'.tr),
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
      appBar: AppBar(title: Text('التوصيل'.tr), actions: [
        IconButton(
          tooltip: 'سجّل كمزود'.tr,
          onPressed: () {
            if (!needLogin(context)) Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProviderJoinScreen()));
          },
          icon: const Icon(Icons.storefront_outlined),
        ),
        TextButton(
          onPressed: () {
            if (!needLogin(context)) Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyOrdersScreen()));
          },
          child: Text('طلباتي'.tr),
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          emojiGrid(context, kDlvKinds, (k) => k == _k, (k) => setState(() => _k = k)),
          const SizedBox(height: 10),
          areaDropdown(_area, (v) => setState(() => _area = v), label: 'منطقتك'.tr),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (l.isEmpty)
            Padding(padding: EdgeInsets.all(40), child: Center(child: Text('ماكو مزودين لهذا الطلب بمنطقتك بعد'.tr)))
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
          areaDropdown(_area, (v) => setState(() => _area = v), label: 'منطقتك'.tr),
          if (!gr) ...[
            const SizedBox(height: 10),
            TextField(controller: _name, decoration: InputDecoration(labelText: 'اسمك'.tr)),
            const SizedBox(height: 10),
            TextField(controller: _ph, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: 'رقمك'.tr)),
            const SizedBox(height: 10),
            TextField(controller: _ph2, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: 'رقم ثاني (اختياري)'.tr)),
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
          TextField(controller: _note, maxLength: 200, decoration: InputDecoration(hintText: 'ملاحظة للمزود (اختياري)'.tr)),
          Text('المجموع التقريبي: ${money(total)}${fee > 0 ? ' (مع التوصيل)' : ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
          Text('السعر النهائي يحسبه السيرفر حسب قائمة المزود.'.tr, style: TextStyle(fontSize: 12)),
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
        appBar: AppBar(title: Text('طلباتي'.tr)),
        body: RefreshIndicator(
          onRefresh: _load,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(16), children: [
                  if (_l.isEmpty) const EmptyState(icon: Icons.home_outlined, color: Color(0xFFF2662B), title: 'ماعندك طلبات سكن', sub: 'انشر طلب وخلّي المؤجرين يجونك'),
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
                                child: Text('إلغاء'.tr),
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
  bool _pickMode = false;
  List<Map<String, dynamic>>? _techs;
  String _pick = '', _pn = '';

  Future<void> _loadTechs() async {
    if (_la == null || _ks.isEmpty) {
      setState(() => _techs = null);
      return snack(context, 'اختار الخدمة وحدد موقعك أول');
    }
    try {
      final r = await sb.rpc('tc_list', params: {'p_la': _la, 'p_lo': _lo, 'p_k': _ks.first, 'p_vh': _needVh ? _vh : ''});
      _techs = [for (final x in (r as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
    } catch (_) {
      _techs = [];
      if (mounted) snack(context, 'تعذر تحميل الفنيين');
    }
    if (mounted) setState(() {});
  }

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
    if (_pickMode && _pick.isEmpty) return snack(context, 'اختار فني من القائمة أو ارجع لخيار أقرب فني');
    setState(() => _busy = true);
    try {
      final id = _rid(), ks = _ks.toList();
      await sb.from('svc').insert({
        'id': id,
        'data': {
          'id': id, 'u': Api.myPhone, 't': ks.first, 'ks': ks, 'la': _la, 'lo': _lo, 'addr': _addr.text.trim(), 'ph': _ph.text.trim(),
          'note': _note.text.trim(), if (_needVh) 'vh': _vh, 'md': [], if (_pickMode && _pick.isNotEmpty) 'pick': _pick, if (_pickMode && _pick.isNotEmpty) 'pn': _pn, 'st': 'new', 'ts': DateTime.now().millisecondsSinceEpoch,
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
        appBar: AppBar(title: Text('الخدمات والفنيين'.tr), actions: [
          TextButton(
            onPressed: () {
              if (!needLogin(context)) Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TechJoinScreen()));
            },
            child: Text('سجّل كفني'.tr),
          ),
        ]),
        body: RefreshIndicator(
          onRefresh: _load,
          child: AbsorbPointer(
            absorbing: _busy,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (_mine.isNotEmpty) ...[
                Text('طلباتي'.tr, style: TextStyle(fontWeight: FontWeight.w800)),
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
                        label: Text('راسل الفني'.tr),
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
                          label: Text('وين الفني؟'.tr),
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
              Text('الخدمات المطلوبة (تقدر تختار أكثر من وحدة)'.tr, style: TextStyle(color: Theme.of(context).hintColor)),
              const SizedBox(height: 6),
              emojiGrid(context, kServices, _ks.contains, (k) => setState(() => _ks.contains(k) ? _ks.remove(k) : _ks.add(k))),
              if (_needVh) ...[const SizedBox(height: 10), Text('نوع السيارة'.tr), chips(kVehicles, _vh, (v) => setState(() => _vh = v))],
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
              TextField(controller: _addr, decoration: InputDecoration(labelText: 'العنوان'.tr, hintText: 'المنطقة، أقرب نقطة دالة'.tr)),
              const SizedBox(height: 10),
              TextField(controller: _ph, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: 'رقم الهاتف'.tr)),
              const SizedBox(height: 10),
              TextField(controller: _note, maxLines: 3, decoration: InputDecoration(hintText: 'اشرح المشكلة (اختياري)'.tr)),
              const SizedBox(height: 6),
              Text('من ينفذ الطلب؟'.tr, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(selectedBackgroundColor: kYellow, selectedForegroundColor: kBlack),
                segments: [
                  ButtonSegment(value: false, icon: const Icon(Icons.place_outlined), label: Text('أقرب فني'.tr)),
                  ButtonSegment(value: true, icon: const Icon(Icons.person_outline), label: Text('أختار فني بنفسي'.tr)),
                ],
                selected: {_pickMode},
                onSelectionChanged: (v) {
                  setState(() {
                    _pickMode = v.first;
                    _pick = '';
                    _pn = '';
                  });
                  if (_pickMode) _loadTechs();
                },
              ),
              const SizedBox(height: 8),
              if (!_pickMode)
                Text('الطلب يروح لأقرب فني متاح، ويوصلك إشعار لما يقبل.'.tr, style: const TextStyle(fontSize: 12))
              else ...[
                if (_pick.isNotEmpty) ListTile(leading: const Icon(Icons.check_circle, color: Colors.green), title: Text('${'الفني المختار'.tr}: $_pn')),
                if (_techs == null)
                  Text('اضغط «حدّث القائمة» بعد اختيار الخدمة والموقع'.tr, style: const TextStyle(fontSize: 12))
                else if (_techs!.isEmpty)
                  Text('ماكو فنيين متاحين هسة بمنطقتك لهذي الخدمة. تكدر ترجع لخيار «أقرب فني»'.tr, style: const TextStyle(fontSize: 12))
                else
                  for (final t in _techs!)
                    Card(
                      child: ListTile(
                        leading: Avatar('${t['pic'] ?? ''}', r: 22),
                        title: Text('${t['n'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text([
                          (t['rt'] is Map && (num.tryParse('${t['rt']['n']}') ?? 0) > 0)
                              ? '★ ${((num.tryParse('${t['rt']['s']}') ?? 0) / (num.tryParse('${t['rt']['n']}') ?? 1)).toStringAsFixed(1)}'
                              : 'جديد'.tr,
                          '${t['jobs'] ?? 0} ${'عمل'.tr}',
                          '${t['km'] ?? '?'} ${'كم'.tr}',
                        ].join(' · ')),
                        trailing: Icon(_pick == '${t['u'] ?? ''}' ? Icons.radio_button_checked : Icons.radio_button_off, color: kYellow),
                        onTap: () => setState(() {
                          _pick = '${t['u'] ?? ''}';
                          _pn = '${t['n'] ?? ''}';
                        }),
                      ),
                    ),
                TextButton.icon(onPressed: _loadTechs, icon: const Icon(Icons.refresh), label: Text('حدّث القائمة'.tr)),
              ],
            ]),
          ),
        ),
        bottomNavigationBar: _Bottom('اطلب فني', _busy, _send),
      );
}

// ======================= housing requests (wants)

const kWhen = {'now': 'هسة', 'month': 'خلال شهر', 'later': 'بعد أكثر من شهر'};

const _wantColors = {
  '': [0xFFFFD54A, 0xFFF5B800],
  'apt': [0xFFB57BEA, 0xFF8A4FD3],
  'annex': [0xFFF78FB3, 0xFFD94F8A],
  'house': [0xFFFF9A3C, 0xFFF2662B],
  'shop': [0xFF4FA3F7, 0xFF2266D6],
  'store': [0xFF8E9AB0, 0xFF5C6780],
  'farm': [0xFF6FD08C, 0xFF2FA65A],
};

class WantsScreen extends StatefulWidget {
  const WantsScreen({super.key});
  @override
  State<WantsScreen> createState() => _WantsScreenState();
}

class _WantsScreenState extends State<WantsScreen> {
  List<Map<String, dynamic>> _mine = [];
  bool _loading = true, _busy = false;
  final Set<String> _ty = {}, _cs = {};
  String _wh = 'now', _g = 'كركوك', _bg = '';
  int _aTab = 0;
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
    final mx = _max.text.trim();
    if (mx.isNotEmpty && int.tryParse(mx) == null) return snack(context, 'اكتب الميزانية أرقام بس');
    setState(() => _busy = true);
    try {
      final id = '${DateTime.now().millisecondsSinceEpoch}', ty = _ty.isEmpty ? <String>['house', 'apt', 'annex'] : _ty.toList();
      await sb.from('wants').insert({
        'id': id,
        'data': {
          'id': id, 'u': Api.myPhone, 'ts': int.parse(id), 'ok': 0, 'pd': 1, 'rj': 0, 'rr': '', 'src': 'play',
          'g': _g, 'cs': _cs.toList(), 't': ty.first, 'ty': ty, 'max': mx.isEmpty ? '' : int.parse(mx), 'rm': _rm == 0 ? '' : _rm,
          'wh': _wh, 'note': _note.text.trim(), 'ph': <String>[], 'bg': _bg,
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

  Widget _wLabel(String t) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 8), child: Text(t.tr, style: const TextStyle(fontWeight: FontWeight.w700)));
  Widget _wPill(String t, bool on, VoidCallback tap) => InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(color: on ? kYellow : kYellow.withValues(alpha: .1), borderRadius: BorderRadius.circular(999), border: Border.all(color: kYellow, width: 1.5)),
          child: Text(t.tr, style: TextStyle(fontWeight: FontWeight.w700, color: on ? kBlack : null)),
        ),
      );
  Widget _areaWrap(List<String> l) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final n in l) _wPill(n, _cs.contains(n), () => setState(() => _cs.contains(n) ? _cs.remove(n) : (_cs.length < 5 ? _cs.add(n) : null))),
      ]);

  String _state(Map<String, dynamic> w) => '${w['rj']}' == '1' ? 'مرفوض ${w['rr'] ?? ''}' : '${w['ok']}' == '1' ? 'منشور، المكاتب تشوفه' : 'بانتظار المراجعة';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('طلبات السكن'.tr)),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : AbsorbPointer(
                absorbing: _busy,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFF6B6B), Color(0xFFD92D20)]),
                      boxShadow: const [BoxShadow(color: Color(0x40D92D20), blurRadius: 16, offset: Offset(0, 6))],
                    ),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('طلبات السكن'.tr, style: GoogleFonts.notoKufiArabic(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text('اكتب شنو تدور عليه، والمكاتب اللي عدهم شي يناسبك يتواصلون وياك'.tr, style: const TextStyle(color: Colors.white, height: 1.5)),
                        ]),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 64,
                        height: 64,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x33FFFFFF)),
                        child: const Icon(Icons.search, color: Colors.white, size: 32),
                      ),
                    ]),
                  ),
                  if (_mine.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text('طلباتي'.tr, style: TextStyle(fontWeight: FontWeight.w800)),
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
                  _wLabel('المحافظة'),
                  DropdownButtonFormField<String>(
                    initialValue: _g,
                    items: [for (final g in kGovs.keys) DropdownMenuItem(value: g, child: Text(g))],
                    onChanged: (v) => setState(() => _g = v ?? _g),
                  ),
                  if (_g == 'كركوك') ...[
                    _wLabel('المناطق (لحد 5، اتركها فاضية لأي منطقة)'),
                    SegmentedButton<int>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(selectedBackgroundColor: kYellow, selectedForegroundColor: kBlack),
                      segments: [ButtonSegment(value: 0, label: Text('مدينة كركوك'.tr)), ButtonSegment(value: 1, label: Text('الأقضية والنواحي'.tr))],
                      selected: {_aTab},
                      onSelectionChanged: (x) => setState(() => _aTab = x.first),
                    ),
                    const SizedBox(height: 10),
                    if (_aTab == 0)
                      _areaWrap([for (final a in kAreas) a[0] as String])
                    else
                      for (final e in kQada.entries) ...[
                        Padding(padding: const EdgeInsets.only(top: 6, bottom: 6), child: Text(e.key.tr, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13))),
                        _areaWrap(e.value),
                      ],
                  ],
                  _wLabel('نوع السكن'),
                  Text('تقدر تختار أكثر من نوع'.tr, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                  const SizedBox(height: 8),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.25,
                    children: [
                      for (final t in const ['', 'apt', 'annex', 'house', 'shop', 'store', 'farm'])
                        Builder(builder: (_) {
                          final on = t.isEmpty ? _ty.isEmpty : _ty.contains(t);
                          final g = _wantColors[t]!;
                          return InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => setState(() => t.isEmpty ? _ty.clear() : (on ? _ty.remove(t) : _ty.add(t))),
                            child: Opacity(
                              opacity: on ? 1 : .55,
                              child: Container(
                                decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: LinearGradient(colors: [Color(g[0]), Color(g[1])])),
                                child: Stack(children: [
                                  Center(
                                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                                      Icon(t.isEmpty ? Icons.search : Icons.home_outlined, color: t.isEmpty ? kBlack : Colors.white, size: 26),
                                      Text((t.isEmpty ? 'أي نوع' : kTypeNames[t] ?? t).tr,
                                          style: TextStyle(color: t.isEmpty ? kBlack : Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                                    ]),
                                  ),
                                  if (on) const PositionedDirectional(top: 6, start: 6, child: Icon(Icons.check_circle, color: Colors.white, size: 20)),
                                ]),
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                  _wLabel('أعلى إيجار شهري (د.ع)'),
                  TextField(controller: _max, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: InputDecoration(hintText: 'مثال: 300000'.tr)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final e in const {200000: '200 ألف', 300000: '300 ألف', 500000: '500 ألف', 1000000: 'مليون'}.entries)
                      _wPill(e.value, _max.text == '${e.key}', () => setState(() => _max.text = _max.text == '${e.key}' ? '' : '${e.key}')),
                  ]),
                  _wLabel('عدد الغرف (أقل شي)'),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (var n = 0; n <= 5; n++) _wPill(n == 0 ? 'مو مهم' : n == 5 ? '+5' : '$n', _rm == n, () => setState(() => _rm = n)),
                  ]),
                  _wLabel('متى تحتاجه؟'),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(selectedBackgroundColor: kYellow, selectedForegroundColor: kBlack),
                    segments: [for (final e in kWhen.entries) ButtonSegment(value: e.key, label: Text(e.value.tr, textAlign: TextAlign.center))],
                    selected: {_wh},
                    onSelectionChanged: (x) => setState(() => _wh = x.first),
                  ),
                  _wLabel('لون خلفية الطلب'),
                  Wrap(spacing: 10, children: [
                    for (final c in const ['', '#F5B800', '#D9480F', '#7B2FF7', '#1E9E5A', '#1F5FE0', '#C8102E'])
                      InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => setState(() => _bg = c),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c.isEmpty ? Colors.white : Color(int.parse('FF${c.substring(1)}', radix: 16)),
                            border: Border.all(color: _bg == c ? kBlack : Colors.black12, width: _bg == c ? 3 : 1),
                          ),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 14),
                  TextField(controller: _note, maxLength: 200, maxLines: 3, decoration: InputDecoration(hintText: 'ملاحظة (اختياري)'.tr)),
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
        appBar: AppBar(title: Text('خطوطي'.tr)),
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
                          Text('🔔 كابتن يطلب رقمك لإعلانك'.tr, style: TextStyle(fontWeight: FontWeight.w800)),
                          Row(children: [
                            FilledButton(onPressed: () => _do('ln_answer', {'p_req': r['id'], 'p_yes': true}, 'تم، يكدر يشوف رقمك'), child: Text('أوافق'.tr)),
                            const SizedBox(width: 8),
                            OutlinedButton(onPressed: () => _do('ln_answer', {'p_req': r['id'], 'p_yes': false}, 'تم الرفض'), child: Text('ارفض'.tr)),
                          ]),
                        ]),
                      ),
                    ),
                  if (_mine.isEmpty) const EmptyState(icon: Icons.person_outline, color: Color(0xFF2E9BD6), title: 'ما نشرت أي إعلان بعد', sub: 'انشر خطك إذا كابتن أو اكتب طلبك إذا تدور على كابتن'),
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
                            TextButton(onPressed: () => _do('ln_renew', {'p_id': p['id']}, 'تم التجديد 10 أيام'), child: Text('تجديد'.tr)),
                            TextButton(onPressed: () => _do('ln_del', {'p_id': p['id']}, 'تم الحذف'), child: Text('حذف'.tr)),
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
                ? Center(child: Text('ابدأ المحادثة'.tr))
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
                Expanded(child: TextField(controller: _c, minLines: 1, maxLines: 4, decoration: InputDecoration(hintText: 'اكتب رسالة'.tr))),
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
          if (d is Map && d['ok'] case true || 1) return null;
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

// ======================= join as technician / delivery provider / add a 24h place

Future<Map<String, dynamic>?> _own(String table) async {
  try {
    final r = await sb.from(table).select('data').eq('data->>u', Api.myPhone);
    return r.isEmpty ? null : Map<String, dynamic>.from(r.first['data'] as Map);
  } catch (_) {
    return null;
  }
}

String reviewState(Map<String, dynamic>? d) => d == null
    ? ''
    : '${d['rj']}' == '1'
        ? 'مرفوض: ${d['rr'] ?? ''}'
        : '${d['ok']}' == '1'
            ? 'مقبول ✓'
            : 'بانتظار موافقة الإدارة';

class TechJoinScreen extends StatefulWidget {
  const TechJoinScreen({super.key});
  @override
  State<TechJoinScreen> createState() => _TechJoinScreenState();
}

class _TechJoinScreenState extends State<TechJoinScreen> {
  Map<String, dynamic>? _me;
  final _n = TextEditingController(), _bio = TextEditingController(), _rad = TextEditingController(text: '10');
  final Set<String> _ks = {}, _vh = {};
  double? _la, _lo;
  String _pic = '', _doc = '';
  bool _busy = false, _loading = true;

  bool get _needVh => _ks.contains('mv') || _ks.contains('rb');

  @override
  void initState() {
    super.initState();
    _own('techs').then((d) {
      if (!mounted) return;
      setState(() {
        _me = d;
        _loading = false;
        if (d != null) {
          _n.text = '${d['n'] ?? ''}';
          _bio.text = '${d['bio'] ?? ''}';
          _rad.text = '${d['rad'] ?? 10}';
          _ks.addAll([for (final k in (d['ks'] as List? ?? const [])) '$k']);
          _vh.addAll([for (final k in (d['vh'] as List? ?? const [])) '$k']);
          _la = (d['la'] as num?)?.toDouble();
          _lo = (d['lo'] as num?)?.toDouble();
          _pic = '${d['pic'] ?? ''}';
          _doc = '${d['doc'] ?? ''}';
        }
      });
    });
  }

  Future<void> _img(String bucket, void Function(String) set) async {
    final f = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1280, maxHeight: 1280, imageQuality: 85);
    if (f == null) return;
    setState(() => _busy = true);
    try {
      final p = await Api.uploadPrivate(bucket, await f.readAsBytes());
      setState(() => set(p));
    } catch (_) {
      if (mounted) snack(context, 'تعذر رفع الصورة');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _send() async {
    if (_n.text.trim().length < 3) return snack(context, 'اكتب اسمك');
    if (_ks.isEmpty) return snack(context, 'اختار تخصص وحد على الأقل');
    if (_needVh && _vh.isEmpty) return snack(context, 'اختار نوع سيارتك');
    if (_la == null) return snack(context, 'حدّد موقعك على الخريطة');
    if (_pic.isEmpty) return snack(context, 'صوّر صورتك الشخصية');
    if (_doc.isEmpty) return snack(context, 'صوّر الهوية');
    setState(() => _busy = true);
    final ph = Api.myPhone;
    final t = {
      'id': ph, 'u': ph, 'n': _n.text.trim(), 'ks': _ks.toList(), 'vh': _needVh ? _vh.toList() : [], 'bio': _bio.text.trim(),
      'la': _la, 'lo': _lo, 'rad': int.tryParse(_rad.text) ?? 10, 'doc': _doc, 'pic': _pic, 'on': 0, 'ok': 0, 'pd': 1, 'rj': 0, 'rr': '',
    };
    try {
      if (_me == null) {
        await sb.from('techs').insert({'id': ph, 'data': t});
      } else {
        await sb.from('techs').update({'data': {..._me!, ...t}}).eq('id', ph);
      }
      if (mounted) {
        snack(context, 'وصل طلبك، الإدارة تراجعه');
        Navigator.of(context).pop();
      }
      return;
    } catch (_) {
      if (mounted) snack(context, 'تعذر الإرسال، تأكد من الإنترنت');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('سجّل كفني'.tr)),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : AbsorbPointer(
                absorbing: _busy,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  if (_me != null) ...[
                    Text('حالة طلبك: ${reviewState(_me)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    if ('${_me!['ok']}' == '1')
                      SwitchListTile(
                        title: Text('متاح لاستلام الطلبات'.tr),
                        value: '${_me!['on']}' == '1',
                        onChanged: (v) async {
                          final d = {..._me!, 'on': v ? 1 : 0};
                          await sb.from('techs').update({'data': d}).eq('id', Api.myPhone);
                          setState(() => _me = d);
                        },
                      ),
                    const Divider(),
                  ],
                  TextField(controller: _n, decoration: InputDecoration(labelText: 'اسمك الكامل'.tr)),
                  const SizedBox(height: 10),
                  Text('تخصصك'.tr),
                  Wrap(spacing: 6, children: [
                    for (final e in kServices.entries)
                      FilterChip(label: Text(e.value), selected: _ks.contains(e.key), onSelected: (v) => setState(() => v ? _ks.add(e.key) : _ks.remove(e.key))),
                  ]),
                  if (_needVh) ...[
                    Text('سيارتك'.tr),
                    Wrap(spacing: 6, children: [
                      for (final e in kVehicles.entries)
                        FilterChip(label: Text(e.value), selected: _vh.contains(e.key), onSelected: (v) => setState(() => v ? _vh.add(e.key) : _vh.remove(e.key))),
                    ]),
                  ],
                  const SizedBox(height: 10),
                  TextField(controller: _bio, maxLength: 300, maxLines: 3, decoration: InputDecoration(hintText: 'نبذة عن شغلك (اختياري)'.tr)),
                  TextField(controller: _rad, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'تشتغل لحد كم كيلومتر من موقعك؟'.tr)),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final p = await pickPoint(context);
                      if (p != null) setState(() {
                        _la = p.$1;
                        _lo = p.$2;
                      });
                    },
                    icon: const Icon(Icons.location_on_outlined),
                    label: Text(_la == null ? 'حدد موقعك على الخريطة' : 'تم تحديد موقعك ✓'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _img('tpic', (p) => _pic = p),
                    icon: const Icon(Icons.face),
                    label: Text(_pic.isEmpty ? 'صوّر صورتك الشخصية' : 'تم رفع صورتك ✓'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _img('kyc', (p) => _doc = p),
                    icon: const Icon(Icons.badge_outlined),
                    label: Text(_doc.isEmpty ? 'صوّر الهوية' : 'تم رفع الهوية ✓'),
                  ),
                  Text('صورة الهوية تشوفها الإدارة بس، للتحقق.'.tr, style: TextStyle(fontSize: 12)),
                ]),
              ),
        bottomNavigationBar: _Bottom(_me == null ? 'أرسل للمراجعة' : 'حفظ', _busy, _send),
      );
}

class ProviderJoinScreen extends StatefulWidget {
  const ProviderJoinScreen({super.key});
  @override
  State<ProviderJoinScreen> createState() => _ProviderJoinScreenState();
}

class _ProviderJoinScreenState extends State<ProviderJoinScreen> {
  Map<String, dynamic>? _me;
  final _n = TextEditingController(), _wa = TextEditingController(), _fee = TextEditingController(text: '0');
  final Set<String> _ks = {}, _ar = {};
  final List<Map<String, dynamic>> _pr = [];
  bool _h24 = true, _busy = false, _loading = true;
  TimeOfDay? _hf, _ht;

  @override
  void initState() {
    super.initState();
    _own('dlv_providers').then((d) {
      if (!mounted) return;
      setState(() {
        _me = d;
        _loading = false;
        if (d != null) {
          _n.text = '${d['n'] ?? ''}';
          _wa.text = '${d['wa'] ?? ''}';
          _fee.text = '${d['fee'] ?? 0}';
          _ks.addAll([for (final k in (d['ks'] as List? ?? const [])) '$k']);
          _ar.addAll([for (final k in (d['ar'] as List? ?? const [])) '$k']);
          _pr.addAll([for (final x in (d['pr'] as List? ?? const [])) if (x is Map) Map<String, dynamic>.from(x)]);
          _h24 = '${d['h24']}' == '1';
        }
      });
    });
  }

  String _fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _addItem() async {
    final n = TextEditingController(), p = TextEditingController(), u = TextEditingController();
    var k = _ks.isEmpty ? 'water' : _ks.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('منتج جديد'.tr),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButton<String>(value: k, items: [for (final e in kDlvKinds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))], onChanged: (v) => set(() => k = v ?? k)),
            TextField(controller: n, decoration: InputDecoration(labelText: 'الاسم'.tr)),
            TextField(controller: p, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'السعر بالدينار'.tr)),
            TextField(controller: u, decoration: InputDecoration(labelText: 'الوحدة'.tr, hintText: 'قنينة، لتر، كيلو'.tr)),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(c, true), child: Text('إضافة'.tr))],
        ),
      ),
    );
    final price = int.tryParse(p.text.trim());
    if (ok != true || n.text.trim().isEmpty || price == null || price <= 0) return;
    setState(() {
      _ks.add(k);
      _pr.add({'k': k, 'n': n.text.trim(), 'p': price, 'u': u.text.trim(), if (k == 'groc') ...{'img': '', 'ic': 'other', 'off': 0}});
    });
  }

  Future<void> _send() async {
    if (_n.text.trim().length < 2) return snack(context, 'اكتب اسم المحل أو اسمك');
    if (_ks.isEmpty || _pr.isEmpty) return snack(context, 'أضف منتج واحد على الأقل');
    if (_ar.isEmpty) return snack(context, 'اختار المناطق اللي توصلها');
    if (!_h24 && (_hf == null || _ht == null) && _me == null) return snack(context, 'حدّد ساعات العمل أو اختار 24 ساعة');
    if (_wa.text.trim().isNotEmpty && !_phoneRe.hasMatch(_wa.text.trim())) return snack(context, 'رقم الواتساب غير صحيح');
    final fee = int.tryParse(_fee.text.trim().isEmpty ? '0' : _fee.text.trim()) ?? -1;
    if (fee < 0 || fee > 50000) return snack(context, 'رسوم التوصيل من 0 إلى 50000');
    setState(() => _busy = true);
    final ph = Api.myPhone;
    final f = {
      'n': _n.text.trim(), 'ks': _ks.toList(), 'ar': _ar.toList(), 'pr': _pr, 'fee': fee, 'h24': _h24 ? 1 : 0,
      'hf': _h24 ? '' : (_hf == null ? '${_me?['hf'] ?? ''}' : _fmt(_hf!)), 'ht': _h24 ? '' : (_ht == null ? '${_me?['ht'] ?? ''}' : _fmt(_ht!)),
      'wa': _wa.text.trim(), 'la': null, 'lo': null, 'ty': _ks.contains('oil') ? 'ps' : '', 'sch': null,
    };
    try {
      if (_me == null) {
        await sb.from('dlv_providers').insert({
          'id': ph,
          'data': {'id': ph, 'u': ph, 'on': 0, 'ok': 0, 'pd': 1, 'rj': 0, 'rr': '', 'rt': {'n': 0, 's': 0}, 'jobs': 0, ...f, 'ts': DateTime.now().millisecondsSinceEpoch},
        });
      } else {
        await sb.from('dlv_providers').update({'data': {..._me!, ...f, 'ok': 0, 'pd': 1, 'rj': 0, 'rr': '', 'on': 0}}).eq('id', ph);
      }
      if (mounted) {
        snack(context, 'تم الإرسال، بانتظار موافقة الإدارة');
        Navigator.of(context).pop();
      }
      return;
    } catch (_) {
      if (mounted) snack(context, 'تعذر الإرسال، تأكد من الإنترنت');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('سجّل كمزود توصيل'.tr)),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : AbsorbPointer(
                absorbing: _busy,
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  if (_me != null) ...[
                    Text('الحالة: ${reviewState(_me)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    if ('${_me!['ok']}' == '1')
                      SwitchListTile(
                        title: Text('مفتوح لاستلام الطلبات'.tr),
                        value: '${_me!['on']}' == '1',
                        onChanged: (v) async {
                          final d = {..._me!, 'on': v ? 1 : 0};
                          await sb.from('dlv_providers').update({'data': d}).eq('id', Api.myPhone);
                          setState(() => _me = d);
                        },
                      ),
                    Text('تعديل الاسم أو المنتجات أو المناطق يرجّع الطلب للمراجعة.'.tr, style: TextStyle(fontSize: 12)),
                    const Divider(),
                  ],
                  TextField(controller: _n, decoration: InputDecoration(labelText: 'اسم المحل أو اسمك'.tr)),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: Text('المنتجات والأسعار'.tr, style: TextStyle(fontWeight: FontWeight.w800))),
                    TextButton.icon(onPressed: _addItem, icon: const Icon(Icons.add), label: Text('أضف'.tr)),
                  ]),
                  for (var i = 0; i < _pr.length; i++)
                    ListTile(
                      dense: true,
                      title: Text('${kDlvKinds[_pr[i]['k']] ?? ''} · ${_pr[i]['n']}'),
                      subtitle: Text('${money(_pr[i]['p'] as num)} / ${_pr[i]['u']}'),
                      trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _pr.removeAt(i))),
                    ),
                  const SizedBox(height: 10),
                  Text('المناطق اللي توصلها (${_ar.length})'),
                  Wrap(spacing: 4, children: [
                    for (final a in kAreas)
                      FilterChip(label: Text(a[0] as String), selected: _ar.contains(a[0]), onSelected: (v) => setState(() => v ? _ar.add(a[0] as String) : _ar.remove(a[0]))),
                  ]),
                  SwitchListTile(title: Text('أشتغل 24 ساعة'.tr), value: _h24, onChanged: (v) => setState(() => _h24 = v), contentPadding: EdgeInsets.zero),
                  if (!_h24)
                    Row(children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 9, minute: 0));
                            if (t != null) setState(() => _hf = t);
                          },
                          child: Text(_hf == null ? 'من ساعة' : 'من ${_fmt(_hf!)}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 21, minute: 0));
                            if (t != null) setState(() => _ht = t);
                          },
                          child: Text(_ht == null ? 'لحد ساعة' : 'لحد ${_fmt(_ht!)}'),
                        ),
                      ),
                    ]),
                  const SizedBox(height: 10),
                  TextField(controller: _fee, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'رسوم التوصيل بالدينار (0 = مجاني)'.tr)),
                  const SizedBox(height: 10),
                  TextField(controller: _wa, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: 'رقم الواتساب (اختياري)'.tr)),
                ]),
              ),
        bottomNavigationBar: _Bottom(_me == null ? 'أرسل للمراجعة' : 'حفظ', _busy, _send),
      );
}

class PlaceAddScreen extends StatefulWidget {
  const PlaceAddScreen({super.key});
  @override
  State<PlaceAddScreen> createState() => _PlaceAddScreenState();
}

class _PlaceAddScreenState extends State<PlaceAddScreen> {
  final _n = TextEditingController(), _ph = TextEditingController(text: Api.myPhone), _wa = TextEditingController();
  String _c = 'ph';
  bool _dv = false, _busy = false;
  double? _la, _lo;
  final List<XFile> _im = [];
  List<Map<String, dynamic>> _mine = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await sb.from('m24_places').select('id,data').eq('data->>u', Api.myPhone);
      _mine = [for (final x in r) Map<String, dynamic>.from(x['data'] as Map)];
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _send() async {
    if (_n.text.trim().length < 3) return snack(context, 'اكتب اسم المكان');
    if (!_phoneRe.hasMatch(_ph.text.trim())) return snack(context, 'رقم الهاتف غير صحيح (07XXXXXXXXX)');
    if (_wa.text.trim().isNotEmpty && !_phoneRe.hasMatch(_wa.text.trim())) return snack(context, 'رقم الواتساب غير صحيح');
    if (_la == null) return snack(context, 'حدد موقع المكان على الخريطة');
    if (_mine.length >= 5) return snack(context, 'تكدر تضيف 5 أماكن بالحد الأقصى');
    setState(() => _busy = true);
    try {
      final im = [for (final f in _im) await Api.upload(await f.readAsBytes(), 'jpg', 'image/jpeg')];
      final id = 'm_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${DateTime.now().microsecond.toRadixString(36)}';
      await sb.from('m24_places').insert({
        'id': id,
        'data': {
          'id': id, 'u': Api.myPhone, 'ok': 0, 'pd': 1, 'hd': 0, 'rc': 0, 'rj': 0, 'rr': '', 'ts': DateTime.now().millisecondsSinceEpoch,
          'n': _n.text.trim(), 'c': _c, 'ph': _ph.text.trim(), 'wa': _wa.text.trim(), 'dv': _dv ? 1 : 0, 'im': im, 'la': _la, 'lo': _lo,
        }
      });
      if (mounted) {
        snack(context, 'تم الإرسال، بانتظار موافقة الإدارة');
        Navigator.of(context).pop();
      }
      return;
    } catch (_) {
      if (mounted) snack(context, 'تعذر الإرسال، تأكد من الإنترنت');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('أضف مكانك'.tr)),
        body: AbsorbPointer(
          absorbing: _busy,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            for (final p in _mine)
              ListTile(
                title: Text('${p['n']}'),
                subtitle: Text(reviewState(p)),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await sb.from('m24_places').delete().eq('id', '${p['id']}');
                    _load();
                  },
                ),
              ),
            if (_mine.isNotEmpty) const Divider(),
            PhotoStrip(_im, max: 3, onChanged: () => setState(() {})),
            const SizedBox(height: 10),
            TextField(controller: _n, decoration: InputDecoration(labelText: 'اسم المكان'.tr)),
            const SizedBox(height: 10),
            chips(kPlaceCats, _c, (v) => setState(() => _c = v)),
            const SizedBox(height: 10),
            TextField(controller: _ph, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: 'رقم الهاتف'.tr)),
            const SizedBox(height: 10),
            TextField(controller: _wa, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: 'واتساب (اختياري)'.tr)),
            CheckboxListTile(value: _dv, onChanged: (v) => setState(() => _dv = v ?? false), title: Text('عدنا توصيل'.tr), contentPadding: EdgeInsets.zero),
            OutlinedButton.icon(
              onPressed: () async {
                final p = await pickPoint(context);
                if (p != null) setState(() {
                  _la = p.$1;
                  _lo = p.$2;
                });
              },
              icon: const Icon(Icons.location_on_outlined),
              label: Text(_la == null ? 'حدد موقع المكان على الخريطة' : 'تم تحديد الموقع ✓'),
            ),
          ]),
        ),
        bottomNavigationBar: _Bottom('أرسل للمراجعة', _busy, _send),
      );
}
