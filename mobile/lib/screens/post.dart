import 'dart:io';

import 'package:flutter/material.dart';
import '../core/fx.dart';
import '../core/theme.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/i18n.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/models.dart';
import '../core/places.dart';
import 'home.dart';
import 'map_pick.dart';
import 'widgets.dart';

/// Add a listing, or edit one of mine when [edit] is given.
class PostScreen extends StatefulWidget {
  final Prop? edit;
  const PostScreen({super.key, this.edit});
  @override
  State<PostScreen> createState() => _PostScreenState();
}

class _Media {
  final String? url; // already uploaded
  final XFile? file; // picked, not uploaded yet
  _Media({this.url, this.file});
}

class _PostScreenState extends State<PostScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(), _price = TextEditingController(), _size = TextEditingController();
  final _desc = TextEditingController(), _phone = TextEditingController(), _city = TextEditingController();
  String _type = 'apt', _purpose = 'rent', _pub = '', _gov = 'كركوك', _area = '', _floor = '', _water = '', _power = '', _deed = '', _st = 'a';
  int _rooms = 0, _baths = 0;
  bool _neg = false, _busy = false;
  double? _lat, _lng;
  final List<_Media> _photos = [];
  _Media? _video;
  String _progress = '';

  bool get _editing => widget.edit != null;

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _price]) {
      c.addListener(() {
        if (mounted) setState(() {});
      });
    }
    final p = widget.edit;
    if (p == null) {
      _phone.text = Api.myPhone;
      return;
    }
    final r = p.raw;
    String s(String k) => (r[k] ?? '').toString();
    _type = p.type.isEmpty ? 'apt' : p.type;
    _purpose = p.purpose;
    _title.text = p.title;
    _price.text = p.price > 0 ? p.price.round().toString() : '';
    _size.text = s('size') == '0' ? '' : s('size');
    _desc.text = p.desc;
    _phone.text = s('phone');
    _gov = p.gov;
    if (kAreas.any((a) => a[0] == p.city)) {
      _area = p.city;
    } else {
      _city.text = p.city;
    }
    _pub = s('pt');
    _floor = s('fl');
    _water = s('wa');
    _power = s('el');
    _deed = s('sd');
    _st = p.status;
    _rooms = int.tryParse(s('rm')) ?? 0;
    _baths = int.tryParse(s('ba')) ?? 0;
    _neg = p.negotiable;
    _lat = p.lat;
    _lng = p.lng;
    _photos.addAll(p.photos.map((u) => _Media(url: u)));
    if (p.video.isNotEmpty) _video = _Media(url: p.video);
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _addPhotos() async {
    final l = await ImagePicker().pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 80, limit: 10 - _photos.length);
    setState(() => _photos.addAll(l.take(10 - _photos.length).map((f) => _Media(file: f))));
  }

  Future<void> _pickVideo() async {
    final f = await ImagePicker().pickVideo(source: ImageSource.gallery, maxDuration: const Duration(minutes: 1));
    if (f == null) return;
    if (await f.length() > 60 * 1024 * 1024) return _snack('الفيديو كبير. اختار فيديو أقصر من دقيقة');
    setState(() => _video = _Media(file: f));
  }

  Future<void> _locate() async {
    final p = await pickPoint(context);
    if (p != null) setState(() {
      _lat = p.$1;
      _lng = p.$2;
    });
  }

  Future<String> _up(_Media m, String kind) async {
    if (m.url != null) return m.url!;
    final f = m.file!;
    final name = f.name.toLowerCase();
    final ext = name.contains('.') ? name.split('.').last.replaceAll('jpeg', 'jpg') : (kind == 'video' ? 'mp4' : 'jpg');
    final type = kind == 'video' ? (ext == 'mov' ? 'video/quicktime' : 'video/mp4') : (ext == 'png' ? 'image/png' : ext == 'webp' ? 'image/webp' : 'image/jpeg');
    return Api.upload(await f.readAsBytes(), ext, type);
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return _snack('أكمل الحقول المعلّمة بالأحمر');
    if (_pub.isEmpty) return _snack('اختر صفتك: مالك أو مكتب أو دلال');
    final price = int.parse(_price.text.trim());
    if (price < 1000) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text('السعر $price دينار فقط. هل هذا صحيح؟\nإذا تقصد $price ألف اكتب ${price * 1000}'),
          actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text('أعدّل'.tr)), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text('صحيح'.tr))],
        ),
      );
      if (ok != true) return;
    }
    setState(() {
      _busy = true;
      _progress = 'جاري رفع الصور...';
    });
    try {
      final urls = <String>[];
      for (var i = 0; i < _photos.length; i++) {
        setState(() => _progress = 'جاري رفع الصور ${i + 1} من ${_photos.length}');
        urls.add(await _up(_photos[i], 'image'));
      }
      var vid = '';
      if (_video != null) {
        setState(() => _progress = 'جاري رفع الفيديو...');
        vid = await _up(_video!, 'video');
      }
      final g = kGovs[_gov];
      final rent = _purpose == 'rent';
      final d = <String, dynamic>{
        't': _type,
        'pp': _purpose,
        'title': _title.text.trim(),
        'city': _gov == 'كركوك' ? _area : _city.text.trim(),
        'gov': _gov,
        'price': price,
        'size': int.tryParse(_size.text.trim()) ?? 0,
        'phone': _phone.text.trim(),
        'desc': _desc.text.trim(),
        'lat': _lat ?? g?[0] ?? 0,
        'lng': _lng ?? g?[1] ?? 0,
        'photos': urls,
        'photo': urls.isEmpty ? '' : urls.first,
        'thumb': urls.isEmpty ? '' : urls.first,
        'vid': vid,
        'pv': 0,
        'neg': _neg ? 1 : 0,
        'rm': _rooms,
        'ba': _baths,
        'mm': 0,
        'mi': 0,
        'pt': _pub,
        'fl': _floor,
        'wa': rent ? _water : '',
        'el': rent ? _power : '',
        'sd': rent ? '' : _deed,
      };
      setState(() => _progress = 'جاري الحفظ...');
      if (_editing) {
        final old = widget.edit!;
        if (_st != old.status && (_st == 'r' || _st == 's')) d['dt'] = DateTime.now().millisecondsSinceEpoch;
        d['st'] = _st;
        await Api.updateProp(old, d);
      } else {
        await Api.addProp(d);
      }
      Listings.instance.load();
      if (!mounted) return;
      if (!_editing) celebrate(context);
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(_editing ? 'تم الحفظ' : 'تم إرسال الإعلان للمراجعة، يظهر بعد موافقة خدمة العملاء'),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text('تمام'.tr))],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      _snack('تعذر الحفظ، تأكد من الإنترنت وحاول مرة ثانية');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Groups the form into white rounded cards, one per section heading, like the site.
  List<Widget> _cards(List<Widget> all) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final out = <Widget>[];
    var cur = <Widget>[];
    void flush() {
      if (cur.isEmpty) return;
      out.add(Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1C1C1C) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: cur),
      ));
      cur = [];
    }

    for (final w in all) {
      if (w is _SecHead) flush();
      (w is _SecHead || cur.isNotEmpty ? cur : out).add(w);
    }
    flush();
    return out;
  }

  Widget _sec(String t) => _SecHead(Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Row(children: [
          Container(width: 4, height: 20, decoration: BoxDecoration(color: kYellow, borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 8),
          Text(t.tr, style: GoogleFonts.notoKufiArabic(fontSize: 17, fontWeight: FontWeight.w800)),
        ]),
      ));

  Widget _chips(Map<String, String> m, String v, ValueChanged<String> on) => Wrap(spacing: 8, runSpacing: 4, children: [
        for (final e in m.entries) ChoiceChip(
            label: Text(e.value.tr),
            selected: v == e.key,
            showCheckmark: false,
            selectedColor: kYellow,
            labelStyle: TextStyle(fontWeight: FontWeight.w700, color: v == e.key ? const Color(0xFF121212) : null),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), onSelected: (_) => setState(() => on(e.key))),
      ]);

  Widget _counter(String label, int v, ValueChanged<int> on) => Row(children: [
        Expanded(child: Text(label.tr)),
        IconButton(onPressed: v > 0 ? () => setState(() => on(v - 1)) : null, icon: const Icon(Icons.remove_circle_outline)),
        SizedBox(width: 28, child: Text('$v', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
        IconButton(onPressed: v < 20 ? () => setState(() => on(v + 1)) : null, icon: const Icon(Icons.add_circle_outline)),
      ]);

  @override
  Widget _steps() {
    final done = [
      _title.text.trim().isNotEmpty && _price.text.trim().isNotEmpty,
      _lat != null && (_gov != 'كركوك' || _area.isNotEmpty),
      _photos.isNotEmpty,
      false,
    ];
    const names = ['المعلومات', 'الموقع', 'الصور', 'نشر الإعلان'];
    final n = done.where((x) => x).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(value: (n + 1) / 4, minHeight: 5, color: const Color(0xFF22B07D), backgroundColor: Colors.black12),
        ),
        const SizedBox(height: 8),
        Row(children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                done[i]
                    ? const Icon(Icons.check_circle, color: Color(0xFF22B07D), size: 20)
                    : CircleAvatar(radius: 10, backgroundColor: i == n ? kYellow : Colors.black12, child: Text('${i + 1}', style: const TextStyle(fontSize: 11, color: kBlack))),
                const SizedBox(width: 4),
                Flexible(child: Text(names[i].tr, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: done[i] || i == n ? FontWeight.w800 : FontWeight.w400))),
              ]),
            ),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rent = _purpose == 'rent';
    final noRooms = const {'land', 'farm', 'shop', 'store'}.contains(_type);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text((_editing ? 'تعديل المنشور' : 'أضف عقاراً').tr, style: GoogleFonts.notoKufiArabic(fontWeight: FontWeight.w800)),
          bottom: PreferredSize(preferredSize: const Size.fromHeight(52), child: _steps()),
        ),
        body: AbsorbPointer(
          absorbing: _busy,
          child: Form(
            key: _form,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 120), children: _cards([
              if (_editing && widget.edit!.rejected && widget.edit!.rejectReason.isNotEmpty)
                Card(
                  color: Colors.red.withValues(alpha: .12),
                  child: Padding(padding: const EdgeInsets.all(12), child: Text('سبب الرفض: ${widget.edit!.rejectReason}\nعدّل الإعلان وراح يرجع للمراجعة')),
                ),
              _sec('نوع العقار'),
              _chips(kTypeNames, _type, (v) => _type = v),
              const SizedBox(height: 8),
              _chips(const {'rent': 'للإيجار', 'sale': 'للبيع'}, _purpose, (v) => _purpose = v),
              _sec('الصور والفيديو'),
              SizedBox(
                height: 96,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  if (_photos.length < 10)
                    _tile(const Icon(Icons.add_a_photo_outlined), _addPhotos, label: 'صور ${_photos.length}/10'),
                  for (var i = 0; i < _photos.length; i++)
                    _thumb(_photos[i], () => setState(() => _photos.removeAt(i)), first: i == 0),
                ]),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _video == null ? _pickVideo : () => setState(() => _video = null),
                icon: Icon(_video == null ? Icons.videocam_outlined : Icons.delete_outline),
                label: Text((_video == null ? 'أضف فيديو (اختياري، أقل من دقيقة)' : 'شيل الفيديو').tr),
              ),
              _sec('المعلومات'),
              TextFormField(
                controller: _title,
                maxLength: 80,
                decoration: InputDecoration(labelText: 'عنوان الإعلان'.tr, hintText: 'مثال: بيت 200 متر حي الواسطي'.tr),
                validator: (v) => (v ?? '').trim().isEmpty ? 'اكتب عنوان'.tr.tr : null,
              ),
              TextFormField(
                controller: _price,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: (rent ? 'الإيجار الشهري (دينار)' : 'السعر (دينار)').tr, hintText: 'مثال: 200000'.tr),
                validator: (v) => (int.tryParse((v ?? '').trim()) ?? 0) > 0 ? null : 'اكتب السعر بالأرقام'.tr,
                onChanged: (_) => setState(() {}),
              ),
              if ((int.tryParse(_price.text) ?? 0) > 0)
                Padding(padding: const EdgeInsets.only(top: 4, right: 4), child: Text(money(int.parse(_price.text)), style: TextStyle(color: Theme.of(context).hintColor))),
              CheckboxListTile(value: _neg, onChanged: (v) => setState(() => _neg = v ?? false), title: Text('قابل للتفاوض'.tr), contentPadding: EdgeInsets.zero),
              TextFormField(controller: _size, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'المساحة م² (اختياري)'.tr)),
              if (!noRooms) ...[
                const SizedBox(height: 8),
                _counter('الغرف', _rooms, (v) => _rooms = v),
                _counter('الحمامات', _baths, (v) => _baths = v),
                const SizedBox(height: 4),
                Text('الطابق'.tr),
                const SizedBox(height: 6),
                _chips(const {'': 'غير محدد', ...kFloor}, _floor, (v) => _floor = v),
              ],
              if (rent) ...[
                _sec('الخدمات'),
                Text('الماء'.tr),
                const SizedBox(height: 6),
                _chips(const {'': 'غير محدد', ...kUtil}, _water, (v) => _water = v),
                const SizedBox(height: 8),
                Text('الكهرباء'.tr),
                const SizedBox(height: 6),
                _chips(const {'': 'غير محدد', ...kUtil}, _power, (v) => _power = v),
              ] else ...[
                _sec('نوع السند'),
                _chips(const {'': 'غير محدد', ...kDeed}, _deed, (v) => _deed = v),
              ],
              _sec('الموقع'),
              DropdownButtonFormField<String>(
                initialValue: _gov,
                decoration: InputDecoration(labelText: 'المحافظة'.tr),
                items: [for (final g in kGovs.keys) DropdownMenuItem(value: g, child: Text(g.tr))],
                onChanged: (v) => setState(() {
                  _gov = v ?? _gov;
                  _area = '';
                }),
              ),
              const SizedBox(height: 10),
              if (_gov == 'كركوك')
                DropdownButtonFormField<String>(
                  initialValue: _area.isEmpty ? null : _area,
                  decoration: InputDecoration(labelText: 'المنطقة'.tr),
                  items: [for (final a in kAreas) DropdownMenuItem(value: a[0] as String, child: Text((a[0] as String).tr))],
                  validator: (v) => (v ?? '').isEmpty ? 'اختار المنطقة'.tr.tr : null,
                  onChanged: (v) => setState(() {
                    _area = v ?? '';
                    final a = kAreas.firstWhere((e) => e[0] == _area);
                    if (_lat == null) {
                      _lat = a[1] as double;
                      _lng = a[2] as double;
                    }
                  }),
                )
              else
                TextFormField(controller: _city, decoration: InputDecoration(labelText: 'المنطقة / الحي'.tr), validator: (v) => (v ?? '').trim().isEmpty ? 'اكتب المنطقة'.tr.tr : null),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _locate,
                icon: const Icon(Icons.my_location),
                label: Text(_lat == null ? 'حدد موقع العقار على الخريطة' : 'الموقع: ${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)} · حدّث'),
              ),
              _sec('التفاصيل'),
              TextFormField(controller: _desc, maxLines: 5, maxLength: 1500, decoration: InputDecoration(hintText: 'اكتب تفاصيل العقار'.tr)),
              _sec('التواصل'),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: 'رقم التواصل'.tr, hintText: '07XXXXXXXXX'),
                validator: (v) => RegExp(r'^07\d{9}$').hasMatch((v ?? '').trim()) ? null : 'رقم عراقي غير صالح'.tr,
              ),
              const SizedBox(height: 10),
              Text('صفتك'.tr),
              const SizedBox(height: 6),
              _chips(kPublisher, _pub, (v) => _pub = v),
              if (_editing) ...[
                _sec('حالة العقار'),
                _chips(kStatus, _st, (v) => _st = v),
              ],
            ])),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
                      const SizedBox(width: 10),
                      Text(_progress),
                    ])
                  : Text((_editing ? 'حفظ التعديل' : 'انشر الإعلان').tr, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(Widget child, VoidCallback tap, {String? label}) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: InkWell(
          onTap: tap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 96,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: Theme.of(context).dividerColor)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [child, if (label != null) Text(label, style: const TextStyle(fontSize: 12))]),
          ),
        ),
      );

  Widget _thumb(_Media m, VoidCallback remove, {bool first = false}) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 96,
            child: Stack(fit: StackFit.expand, children: [
              m.url != null ? Img(m.url!) : Image.file(File(m.file!.path), fit: BoxFit.cover, cacheWidth: 240),
              Positioned(top: 2, left: 2, child: IconButton.filled(iconSize: 16, style: IconButton.styleFrom(backgroundColor: Colors.black54, minimumSize: const Size(28, 28)), onPressed: remove, icon: const Icon(Icons.close))),
              if (first) Positioned(bottom: 0, left: 0, right: 0, child: Container(color: Colors.black54, padding: const EdgeInsets.all(2), child: Text('الرئيسية'.tr, textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 11)))),
            ]),
          ),
        ),
      );
}



class _SecHead extends StatelessWidget {
  final Widget child;
  const _SecHead(this.child);
  @override
  Widget build(BuildContext context) => child;
}
