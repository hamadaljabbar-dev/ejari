import 'package:app/core/models.dart';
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
}
