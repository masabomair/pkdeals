import 'package:flutter_test/flutter_test.dart';
import 'package:pk_deals/data.dart';
import 'package:pk_deals/taste.dart';
import 'package:shared_preferences/shared_preferences.dart';

Deal deal(
  String id, {
  String brand = 'zeen',
  String gender = 'Women',
  String category = 'Unstitched',
  String? fabric = 'Lawn',
  int price = 3000,
  int off = 40,
}) => Deal(
  id: '$brand-$id',
  brand: brand,
  title: id,
  url: 'https://x/products/$id',
  image: 'https://img/$id.jpg',
  gender: gender,
  category: category,
  fabric: fabric,
  price: price,
  was: price * 100 ~/ (100 - off),
  off: off,
);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Taste.init();
    await Taste.clear();
  });

  test('likes raise similar deals, nopes lower them', () async {
    final lawn = deal('a');
    final kids = deal(
      'b',
      gender: 'Kids',
      category: 'Ready to Wear',
      fabric: 'Denim',
    );
    for (var i = 0; i < 3; i++) {
      await Taste.like(deal('l$i', brand: 'b$i'));
      await Taste.nope(
        deal(
          'k$i',
          gender: 'Kids',
          category: 'Ready to Wear',
          fabric: 'Denim',
          brand: 'c$i',
        ),
      );
    }
    expect(Taste.score(lawn), greaterThan(0));
    expect(Taste.score(kids), lessThan(0));
    expect(Taste.ready, isTrue);
  });

  test('For you puts liked style ahead of a bigger discount', () async {
    for (var i = 0; i < 4; i++) {
      await Taste.like(deal('l$i', brand: 'b$i'));
    }
    final liked = deal('x', off: 40);
    final other = deal(
      'y',
      gender: 'Men',
      category: 'Ready to Wear',
      fabric: 'Cotton',
      brand: 'm',
      price: 15000,
      off: 60,
    );
    expect(Taste.rank(liked), greaterThan(Taste.rank(other)));
  });

  test('starter deck is varied: no brand twice on the first pass', () {
    final all = [
      for (var b = 0; b < 12; b++)
        for (var i = 0; i < 5; i++)
          deal(
            '$b-$i',
            brand: 'brand$b',
            price: 1000 + 3000 * i,
            fabric: ['Lawn', 'Cotton', 'Silk'][i % 3],
          ),
    ];
    final deck = Taste.starterDeck(all, 'Women');
    expect(deck.length, 10);
    expect(deck.map((d) => d.brand).toSet().length, 10);
  });

  test('daily deck skips what was already swiped', () async {
    final all = [for (var i = 0; i < 40; i++) deal('$i', brand: 'b${i % 8}')];
    for (var i = 0; i < 5; i++) {
      await Taste.like(all[i]);
      await Taste.markSwiped(all[i]);
    }
    final deck = Taste.dailyDeck(all, 'Women');
    expect(deck.any((d) => all.take(5).contains(d)), isFalse);
    expect(deck.length, 10);
  });

  test('decks are random: two draws are not the same', () {
    final all = [
      for (var b = 0; b < 30; b++)
        for (var i = 0; i < 10; i++)
          deal('$b-$i', brand: 'brand$b', price: 800 + 900 * i),
    ];
    final a = Taste.starterDeck(all, 'Women').map((d) => d.id).toList();
    final b = Taste.starterDeck(all, 'Women').map((d) => d.id).toList();
    expect(a, isNot(equals(b)));
  });
}
