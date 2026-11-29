import 'package:flutter_test/flutter_test.dart';
import 'package:pk_deals/analytics.dart';

void main() {
  test('Shop links are tagged as coming from Sale Mela', () {
    final t = Uri.parse(tagged('https://zeen.com.pk/products/lawn-shirt'));
    expect(t.host, 'zeen.com.pk');
    expect(t.path, '/products/lawn-shirt');
    expect(t.queryParameters['utm_source'], 'salemela');
    expect(t.queryParameters['utm_medium'], 'app');
  });

  test('existing query parameters are kept', () {
    final t = Uri.parse(
      tagged('https://a.pk/products/x?variant=12', medium: 'share'),
    );
    expect(t.queryParameters['variant'], '12');
    expect(t.queryParameters['utm_medium'], 'share');
  });

  test('a broken link is left as it is', () {
    expect(tagged('not a link'), 'not a link');
  });
}
