import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'screens.dart';
import 'ui.dart';

final navigatorKey = GlobalKey<NavigatorState>();

/// Opens what a notification (or inbox item) is about: `deal:<id>` opens
/// that saved product, anything else is a brand id and opens its deals.
Future<void> openPayload(String payload) async {
  if (payload.isEmpty) return;
  if (payload.startsWith('deal:')) {
    final id = payload.substring(5);
    final d =
        Prefs.saved.where((x) => x.id == id).firstOrNull ??
        Store.i.dealById[id];
    final c = navigatorKey.currentContext;
    if (d != null && c != null && c.mounted) {
      await showProduct(c, d);
      return;
    }
    // no longer saved: show the brand instead
    payload = id.split('-').first;
  }
  // wait (up to 15 s) for the deals to load, then open the brand page
  for (var i = 0; i < 30 && Store.i.brandById[payload] == null; i++) {
    await Future.delayed(const Duration(milliseconds: 500));
  }
  final b = Store.i.brandById[payload];
  if (b == null) return;
  navigatorKey.currentState?.push(
    MaterialPageRoute(builder: (_) => DealsScreen(brand: b)),
  );
}
