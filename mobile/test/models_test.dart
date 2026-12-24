import 'package:app/core/api.dart';
import 'package:app/core/models.dart';
import 'package:app/core/social.dart';
import 'package:app/screens/sections.dart';
import 'package:app/screens/stories.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('photos are read from a stringified list', () {
    final p = Prop({'photos': "['https://media.ejari.site/a.jpg', 'https://media.ejari.site/b.jpg']"});
    expect(p.photos, ['https://media.ejari.site/a.jpg', 'https://media.ejari.site/b.jpg']);
  });
  test('photos fall back to the single photo', () {
    expect(Prop({'photo': 'https://x/y.jpg'}).photos, ['https://x/y.jpg']);
  });
  test('legacy type codes give type and purpose', () {
    final p = Prop({'t': 'housesale'});
    expect(p.type, 'house');
    expect(p.isRent, false);
    expect(Prop({'t': 'apt', 'pp': 'sale'}).purpose, 'sale');
  });
  test('money groups thousands', () {
    expect(money(300000), '300,000 د.ع');
    expect(money(25000000), '25,000,000 د.ع');
  });
  test('only approved listings are visible', () {
    expect(Prop({'ok': '1'}).visible, true);
    expect(Prop({'ok': '0'}).visible, false);
  });
  test('listings expire 10 days after posting or renewal', () {
    final now = DateTime.fromMillisecondsSinceEpoch(1800000000000);
    final day = 86400000;
    expect(Prop({'id': '${1800000000000 - 3 * day}'}).daysLeft(now), 7);
    expect(Prop({'id': '${1800000000000 - 11 * day}'}).fresh(now), false);
    expect(Prop({'id': '${1800000000000 - 11 * day}', 'rn': 1800000000000 - day}).fresh(now), true);
  });
  test('phone comes from the sign-in email', () {
    expect(Api.phoneOf('07701234567@ejari.site'), '07701234567');
    expect(Api.phoneOf(null), '');
  });
  test('chat partner is the other side of the listing chat', () {
    final t = Thread('5|07800000002', [Msg({'f': '07800000002', 'a': '07800000001', 'b': '07800000002', 't': 'hi', 'ts': 1})]);
    expect(t.other('07800000001'), '07800000002');
    expect(t.other('07800000002'), '07800000001');
    expect(t.propId, '5');
  });
  test('car items read make, model, year and dollar price', () {
    final c = Item('c', {'mk': 'جيب', 'md': 'شيروكي', 'yr': 2011, 'p': 15500, 'cu': 'u', 'fu': 'b', 'u': '07700000000'});
    expect(c.title, 'جيب شيروكي 2011');
    expect(c.price, r'$15,500');
    expect(c.badge, 'بنزين');
    expect(Item('m', {'p': 50000, 'c': 'elec', 'ph': ['x']}).price, '50,000 د.ع');
  });
  test('stories: unseen owners come first', () {
    final st = Stories.instance;
    st.all = [Story({'id': '1', 'u': 'a', 'ts': 5}), Story({'id': '2', 'u': 'b', 'ts': 3})];
    st.seen.add('1');
    expect(st.owners, ['b', 'a']);
    expect(Story({'k': 'v'}).video, true);
  });
}
