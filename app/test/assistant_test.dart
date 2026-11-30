import 'package:flutter_test/flutter_test.dart';
import 'package:pk_deals/assistant.dart';
import 'package:pk_deals/data.dart';

Brand brand(String id, String name) =>
    Brand.fromJson({'id': id, 'name': name, 'domain': '$id.pk'});

final brands = [
  brand('khaadi', 'Khaadi'),
  brand('gulahmed', 'Gul Ahmed'),
  brand('junaidjamshed', 'J. (Junaid Jamshed)'),
  brand('zeen', 'Zeen'),
  brand('sapphire', 'Sapphire'),
];

void main() {
  test('lawn 3 piece under 3000 for my sister', () {
    final u = understand('lawn 3 piece under 3000 for my sister', brands);
    expect(u.intent, AskIntent.search);
    expect(u.filters.gender, 'Women');
    expect(u.filters.fabrics, {'Lawn'});
    expect(u.filters.pieces, {3});
    expect(u.filters.priceMax, 3000);
    expect(u.extra, isEmpty);
  });

  test('Roman Urdu: bachon ke liye kurte 2k se kam', () {
    final u = understand('bachon ke liye kurte 2k se kam', brands);
    expect(u.filters.gender, 'Kids');
    expect(u.filters.kinds, {'Shirts & Tops'});
    expect(u.filters.priceMax, 2000);
  });

  test('men black kurta', () {
    final u = understand("men's black kurta", brands);
    expect(u.filters.gender, 'Men');
    expect(u.filters.colors, {'Black'});
    expect(u.filters.kinds, {'Shirts & Tops'});
  });

  test('eid outfit means formal fabrics', () {
    final u = understand('eid outfit for my wife', brands);
    expect(u.filters.gender, 'Women');
    expect(u.filters.fabrics, contains('Chiffon'));
    expect(u.labels, contains('Eid & formal'));
  });

  test('winter unstitched khaddar', () {
    final u = understand('winter unstitched khaddar', brands);
    expect(u.filters.types, {'Unstitched'});
    expect(u.filters.fabrics, {
      'Khaddar',
    }); // a named fabric wins over the season
  });

  test('between 2000 and 4000, and 50% off', () {
    final u = understand(
      'suits between 2000 and 4000 at least 50% off',
      brands,
    );
    expect(u.filters.priceMin, 2000);
    expect(u.filters.priceMax, 4000);
    expect(u.filters.minOff, 50);
  });

  test('is khaadi on sale? asks about the brand', () {
    final u = understand('is khaadi on sale?', brands);
    expect(u.intent, AskIntent.brandStatus);
    expect(u.brands.single.id, 'khaadi');
  });

  test('a brand with a product is a search in that brand', () {
    final u = understand('gul ahmed lawn', brands);
    expect(u.intent, AskIntent.search);
    expect(u.filters.brands, {'gulahmed'});
    expect(u.filters.fabrics, {'Lawn'});
  });

  test('jj means Junaid Jamshed', () {
    expect(understand('jj kurta', brands).filters.brands, {'junaidjamshed'});
  });

  test('little girls means kids, girls alone means women', () {
    expect(
      understand('frock for little girls', brands).filters.gender,
      'Girls',
    );
    expect(understand('girls kurti', brands).filters.gender, 'Women');
  });

  test('cheapest, new today, last size', () {
    expect(understand('cheapest jeans', brands).filters.sort, SortBy.low);
    expect(understand('new today', brands).filters.newOnly, isTrue);
    expect(understand('last size deals', brands).filters.lastChance, isTrue);
  });

  test('greetings, thanks and help', () {
    expect(understand('Assalam o alaikum', brands).intent, AskIntent.greet);
    expect(understand('hi', brands).intent, AskIntent.greet);
    expect(understand('thanks!', brands).intent, AskIntent.thanks);
    expect(understand('help', brands).intent, AskIntent.help);
  });

  test('unknown product words are kept to search titles', () {
    expect(understand('peshwas for wedding', brands).extra, ['peshwas']);
  });

  test('t-shirt and off white are understood', () {
    final u = understand('off white t-shirt', brands);
    expect(u.filters.colors, {'White'});
    expect(u.filters.kinds, {'Shirts & Tops'});
  });

  test('Roman Urdu spelled many ways', () {
    for (final t in [
      'mjhe bachu k bta den',
      'mujhe bachon ke liye dikhao',
      'bacho k kapre',
      'bchon ke liye kuch',
    ]) {
      final u = understand(t, brands);
      expect(u.filters.gender, 'Kids', reason: t);
      expect(u.extra, isEmpty, reason: t);
    }
  });

  test('Roman Urdu items, colours and occasions', () {
    final u = understand('abbu ke liye kaala kurta 3 hazar tak', brands);
    expect(u.filters.gender, 'Men');
    expect(u.filters.colors, {'Black'});
    expect(u.filters.kinds, {'Shirts & Tops'});
    expect(u.filters.priceMax, 3000);
    // "kurta" is kept, so black T-shirts don't come first
    expect(u.extra, contains('kurta'));
    expect(u.labels, contains('Kurta'));
    expect(u.labels, isNot(contains('Shirts & Tops')));
    final w = understand('behen ki shadi ke liye jora', brands);
    expect(w.filters.gender, 'Women');
    expect(w.filters.kinds, {'Suits & Sets'});
    expect(w.labels, contains('Wedding & formal'));
    expect(understand('sardiyon ke kapray', brands).labels, contains('Winter'));
    expect(understand('qameez shalwar', brands).filters.kinds, {
      'Shirts & Tops',
      'Bottoms',
    });
  });

  test('gibberish is not understood as anything', () {
    final u = understand('xyzzy qwrt', brands);
    expect(u.labels, isEmpty);
  });

  test('boys, girls and ages', () {
    expect(understand('beti ke liye frock', brands).filters.gender, 'Girls');
    expect(understand('kurta for my son', brands).filters.gender, 'Boys');
    expect(understand('bachon ke kapre', brands).filters.gender, 'Kids');
    final u = understand('beta 5 saal ke liye jacket', brands);
    expect(u.filters.gender, 'Boys');
    expect(u.filters.ages, {2}); // 4–6 years
    final v = understand('dress for 2-3 years old', brands);
    expect(v.filters.gender, 'Kids');
    expect(v.filters.ages, {1}); // 1–3 years
    expect(understand('6 months baby', brands).filters.ages, {0});
  });
}
