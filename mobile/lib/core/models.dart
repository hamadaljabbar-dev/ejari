// Property listing, read from props_public.data (same JSON the web app uses).

const kTypeNames = {
  'apt': 'شقة', 'annex': 'مشتمل', 'house': 'بيت', 'farm': 'مزرعة', 'shop': 'محل',
  'store': 'مخزن', 'land': 'قطعة أرض', 'mall': 'مجمع تجاري', 'complex': 'مجمع سكني',
};
// Old combined type codes -> [type, purpose].
const _legacy = {
  'housesale': ['house', 'sale'], 'aptsale': ['apt', 'sale'], 'farm': ['farm', 'sale'], 'farmrent': ['farm', 'rent'],
  'store': ['store', 'rent'], 'shop': ['shop', 'rent'], 'land': ['land', 'sale'], 'complex': ['complex', 'sale'],
  'house': ['house', 'rent'], 'apt': ['apt', 'rent'],
};
const kPublisher = {'o': 'مالك', 'f': 'مكتب عقاري', 'b': 'دلال'};
const kDeed = {'m': 'الطابو الصرف', 'j': 'الطابو المشترك', 'z': 'عقد زراعي', 't': 'قيد مؤقت', 's': 'مساطحة / حق تصرف'};
const kFloor = {'g': 'أرضي', '2': 'الطابق الثاني', '3': 'الطابق الثالث', '4': 'رابع فأكثر'};
const kUtil = {'o': 'على المؤجر', 't': 'على المستأجر'};

String _s(Object? v) => v == null ? '' : v.toString();

class Prop {
  final Map<String, dynamic> raw;
  Prop(this.raw);
  factory Prop.fromJson(Map<String, dynamic> j) => Prop(j);

  String get id => _s(raw['id']);
  String get t => _s(raw['t']);
  String get type => (_legacy[t] ?? [t])[0];
  String get purpose => _s(raw['pp']).isNotEmpty ? _s(raw['pp']) : (_legacy[t] ?? ['', 'rent'])[1];
  bool get isRent => purpose == 'rent';
  String get typeLabel => '${kTypeNames[type] ?? ''} · ${isRent ? 'للإيجار' : 'للبيع'}';
  String get title => _s(raw['title']);
  String get desc => _s(raw['desc']);
  String get gov => _s(raw['gov']).isEmpty ? 'كركوك' : _s(raw['gov']);
  String get city => _s(raw['city']);
  num get price => num.tryParse(_s(raw['price'])) ?? 0;
  bool get negotiable => _s(raw['neg']) == '1';
  String get rooms => _s(raw['rm']);
  String get baths => _s(raw['ba']);
  String get size => _s(raw['size']);
  String get floor => kFloor[_s(raw['fl'])] ?? '';
  String get deed => kDeed[_s(raw['sd'])] ?? '';
  String get water => kUtil[_s(raw['wa'])] ?? '';
  String get power => kUtil[_s(raw['el'])] ?? '';
  String get publisher => kPublisher[_s(raw['pt'])] ?? '';
  String get phone => _s(raw['phone']).isNotEmpty ? _s(raw['phone']) : _s(raw['owner']);
  String get video => _s(raw['vid']);
  bool get pinned => _s(raw['pin']).isNotEmpty && _s(raw['pin']) != '0';
  double? get lat => double.tryParse(_s(raw['lat']));
  double? get lng => double.tryParse(_s(raw['lng']));
  bool get visible => _s(raw['ok']) == '1' || raw['ok'] == true;
  num get sortKey => (pinned ? 1e15 : 0) + (num.tryParse(id) ?? 0);

  /// photos may be a JSON list or a stringified list: pick every URL either way.
  List<String> get photos {
    final p = raw['photos'];
    final list = p is List
        ? p.map(_s).toList()
        : RegExp(r'https?://[^\s,\]\x27"]+').allMatches(_s(p)).map((m) => m.group(0)!).toList();
    if (list.isEmpty && _s(raw['photo']).isNotEmpty) list.add(_s(raw['photo']));
    return list;
  }

  String get thumb => _s(raw['thumb']).isNotEmpty ? _s(raw['thumb']) : (photos.isEmpty ? '' : photos.first);
}

String money(num n) {
  final s = n.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '$b د.ع';
}
