import 'package:flutter_test/flutter_test.dart';
import 'package:pk_deals/data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('people from before first-run setup skip it', () async {
    SharedPreferences.setMockInitialValues({'lastSnapshot': '{}'});
    await Prefs.init();
    expect(Prefs.onboarded, isTrue);
  });

  test('closing the app halfway through setup shows setup again', () async {
    // first open: setup starts, deals load in the background
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    expect(Prefs.onboarded, isFalse);
    final p = await SharedPreferences.getInstance();
    await p.setString('lastSnapshot', '{}');
    // next open: still not set up
    await Prefs.init();
    expect(Prefs.onboarded, isFalse);
  });
}
