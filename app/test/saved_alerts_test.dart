import 'package:flutter_test/flutter_test.dart';
import 'package:pk_deals/alerts.dart';
import 'package:pk_deals/data.dart';
import 'package:pk_deals/live.dart';

final deal = Deal(
  id: 'zeen-1',
  brand: 'zeen',
  title: 'Lawn Shirt',
  url: 'https://zeen.com.pk/products/lawn-shirt',
  gender: 'Women',
  category: 'Ready to Wear',
  price: 3000,
  was: 5000,
  off: 40,
);

LiveInfo live({
  bool inStock = true,
  bool onSale = true,
  int price = 3000,
  int was = 5000,
  List<String> sizes = const ['S', 'M', 'L'],
}) => LiveInfo(
  inStock: inStock,
  onSale: onSale,
  price: price,
  was: was,
  sizes: sizes,
);

Map<String, dynamic> st(LiveInfo l) => itemStateOf(l);

void main() {
  test('first check only records the item', () {
    expect(itemChange(null, live(price: 1000), deal, 'Zeen'), isNull);
  });

  test('price drop', () {
    final a = itemChange(st(live()), live(price: 2500), deal, 'Zeen')!;
    expect(a.title, 'Price dropped: Lawn Shirt');
    expect(a.body, contains('Rs 2,500'));
    expect(a.body, contains('was Rs 3,000'));
    expect(a.open, 'deal:zeen-1');
  });

  test('price going up is not news', () {
    expect(itemChange(st(live()), live(price: 3500), deal, 'Zeen'), isNull);
  });

  test('back in stock', () {
    final old = st(live(inStock: false, onSale: false, sizes: []));
    final a = itemChange(old, live(), deal, 'Zeen')!;
    expect(a.title, startsWith('Back in stock'));
  });

  test('back on sale counts as back', () {
    final old = st(live(onSale: false));
    expect(itemChange(old, live(), deal, 'Zeen')!.title, startsWith('Back'));
  });

  test('only one size left', () {
    final a = itemChange(st(live()), live(sizes: ['M']), deal, 'Zeen')!;
    expect(a.title, startsWith('Only 1 size left'));
    expect(a.body, contains('Size M'));
  });

  test('one size before and after is quiet', () {
    final old = st(live(sizes: ['M']));
    expect(itemChange(old, live(sizes: ['M']), deal, 'Zeen'), isNull);
  });

  test('sold out now never alerts', () {
    final now = live(inStock: false, onSale: false, sizes: []);
    expect(itemChange(st(live()), now, deal, 'Zeen'), isNull);
  });
}
