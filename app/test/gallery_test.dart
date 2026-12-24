import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pk_deals/data.dart';
import 'package:pk_deals/live.dart';

Deal deal(String id) => Deal(
  id: id,
  brand: 'limelight',
  title: 'Shirt',
  url: 'https://x.pk/products/a',
  gender: 'Women',
  category: 'Ready to Wear',
  price: 1,
  was: 2,
  off: 50,
);

void main() {
  test('extra photos come from the file the collector put them in', () async {
    final asked = <String>[];
    final client = MockClient((q) async {
      asked.add(q.url.path);
      return http.Response(
        jsonEncode({
          '8556283822168': ['https://a/2.jpg', 'https://a/3.jpg'],
        }),
        200,
      );
    });
    final d = deal('limelight-8556283822168'); // 8556283822168 % 251 == 0
    expect(await morePhotos(d, client: client), [
      'https://a/2.jpg',
      'https://a/3.jpg',
    ]);
    await morePhotos(d, client: client);
    expect(asked, ['/pkdeals/data/g/0.json']); // the second time from memory
  });

  test('no photos stored, an odd id or a server error give none', () async {
    final missing = MockClient((_) async => http.Response('{}', 200));
    final down = MockClient((_) async => http.Response('', 500));
    expect(await morePhotos(deal('limelight-7'), client: missing), isEmpty);
    expect(await morePhotos(deal('limelight-8'), client: down), isEmpty);
    expect(gallerySlot('sapphire-ABC12'), isNull);
  });
}
