import 'package:flutter_test/flutter_test.dart';
import 'package:pk_deals/data.dart';

void main() {
  test('size labels give ages in months', () {
    expect(ageOfSize('2-3Y'), (24, 47));
    expect(ageOfSize('7-8 Y'), (84, 107));
    expect(ageOfSize('04-05Y'), (48, 71));
    expect(ageOfSize('6-9 M'), (6, 9));
    expect(ageOfSize('18/24-M'), (18, 24));
    expect(ageOfSize('9/10-Y'), (108, 131));
    expect(ageOfSize('4 Y'), (48, 59));
    expect(ageOfSize('04y'), (48, 59));
    expect(ageOfSize('3+'), (36, 59));
    expect(ageOfSize('M'), isNull);
    expect(ageOfSize('32'), isNull);
  });

  test('sizes map to age groups', () {
    expect(ageBandsOf(['6-9 M']), {0});
    expect(ageBandsOf(['2-3Y', '4-5Y']), {1, 2});
    expect(ageBandsOf(['11-12Y', '13-14Y']), {4, 5});
    expect(ageBandsOf(['S', 'M']), isEmpty);
  });

  Deal kid(String? who) => Deal(
    id: 'x-$who',
    brand: 'x',
    title: 't',
    url: 'u',
    gender: 'Kids',
    category: 'Ready to Wear',
    price: 1,
    was: 2,
    off: 50,
    kid: who,
  );

  test('boys and girls; unclear kids items count for both', () {
    expect(isFor(kid('Boys'), 'Boys'), isTrue);
    expect(isFor(kid('Boys'), 'Girls'), isFalse);
    expect(isFor(kid(null), 'Boys'), isTrue);
    expect(isFor(kid(null), 'Girls'), isTrue);
    expect(isFor(kid('Girls'), 'Kids'), isTrue); // older saved setting
    expect(isFor(kid('Girls'), 'Women'), isFalse);
  });
}
