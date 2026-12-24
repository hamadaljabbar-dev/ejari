import 'package:app/core/api.dart';
import 'package:app/core/models.dart';
import 'package:app/core/social.dart';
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
}
