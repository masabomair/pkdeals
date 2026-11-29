import 'dart:convert';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart' show Color;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'data.dart';
import 'inbox.dart';
import 'live.dart';

/// One notification to show.
class SaleAlert {
  final String brandId, title, body;

  /// What tapping opens: a brand id, or `deal:<id>` for a saved item.
  final String open;
  const SaleAlert(this.brandId, this.title, this.body, {String? open})
    : open = open ?? brandId;
  @override
  String toString() => '$title — $body';
}

/// Pure rule: compares the last snapshot with fresh brand data and decides
/// which favourite brands deserve a notification. Kept free of plugins so it
/// can be unit-tested.
///
/// - a sale starts (0 items on sale before, some now)
/// - the biggest discount rises by 10 points or more
/// - the number of items on sale at least doubles (and grows by 50+)
/// Brands seen for the first time never alert (no "before" to compare).
List<SaleAlert> saleChanges(
  Map<String, dynamic> before,
  List<Map<String, dynamic>> brands,
  Set<String> favs,
) {
  final out = <SaleAlert>[];
  for (final b in brands) {
    final id = b['id'] as String;
    final name = b['name'] as String? ?? id;
    final onSale = _onSale(b);
    final manual = b['manual'] == true; // sale set by hand: no item count
    final maxOff = (b['max_off'] ?? 0) as int;
    final old = before[id] as Map<String, dynamic>?;
    if (old == null || !favs.contains(id) || onSale == 0) continue;
    final wasOnSale = (old['on_sale'] ?? 0) as int;
    final wasMax = (old['max_off'] ?? 0) as int;
    if (wasOnSale == 0) {
      out.add(
        SaleAlert(
          id,
          '$name sale is live!',
          manual
              ? 'Up to $maxOff% off on $name\'s website. Tap to shop.'
              : '${plain(onSale)} items on sale, up to $maxOff% off. Tap to see the deals.',
        ),
      );
    } else if (maxOff >= wasMax + 10) {
      out.add(
        SaleAlert(
          id,
          '$name: bigger discounts',
          'Now up to $maxOff% off (was $wasMax%). Tap to see the deals.',
        ),
      );
    } else if (onSale >= wasOnSale * 2 && onSale - wasOnSale >= 50) {
      out.add(
        SaleAlert(
          id,
          '$name added more to the sale',
          '${plain(onSale)} items now on sale, up to $maxOff% off.',
        ),
      );
    }
  }
  return out;
}

/// What the hourly check remembers about a saved item.
Map<String, dynamic> itemStateOf(LiveInfo l) => {
  'ok': l.inStock && l.onSale,
  'p': l.price,
  'n': l.sizes.length,
};

/// Pure rule for one saved item: compares what the brand's site said last
/// time with what it says now. The first check of an item only records it.
///
/// - back in stock (and still on sale)
/// - the sale price dropped further
/// - only one size is left (there were more before)
SaleAlert? itemChange(
  Map<String, dynamic>? old,
  LiveInfo now,
  Deal d,
  String brand,
) {
  if (old == null) return null;
  final ok = now.inStock && now.onSale;
  if (!ok || now.price == null) return null;
  final wasOk = old['ok'] == true;
  final oldPrice = old['p'] as int?;
  final oldSizes = (old['n'] ?? 0) as int;
  final open = 'deal:${d.id}';
  final off = now.off ?? d.off;
  if (!wasOk) {
    return SaleAlert(
      d.brand,
      'Back in stock: ${d.title}',
      'Saved item is available again at $brand, now ${rupees(now.price!)} ($off% off).',
      open: open,
    );
  }
  if (oldPrice != null && now.price! < oldPrice) {
    return SaleAlert(
      d.brand,
      'Price dropped: ${d.title}',
      'Now ${rupees(now.price!)}, was ${rupees(oldPrice)}. $off% off at $brand.',
      open: open,
    );
  }
  if (oldSizes > 1 && now.sizes.length == 1) {
    return SaleAlert(
      d.brand,
      'Only 1 size left: ${d.title}',
      'Size ${now.sizes.first} is the last one in stock at $brand. Tap to see it.',
      open: open,
    );
  }
  return null;
}

/// Items on sale; a brand set by hand counts as 1 while its sale is live.
int _onSale(Map<String, dynamic> b) {
  final n = (b['on_sale'] ?? 0) as int;
  return n > 0 ? n : (b['sale_live'] == true ? 1 : 0);
}

Map<String, dynamic> snapshotOf(List<Map<String, dynamic>> brands) => {
  for (final b in brands)
    b['id'] as String: {
      'on_sale': _onSale(b),
      'max_off': (b['max_off'] ?? 0) as int,
    },
};

/// Sale alerts with no server: every hour Android wakes the app in the
/// background (and the app also checks each time it opens). It downloads
/// brands.json, compares it with what it saw last time, and notifies about
/// favourite brands whose sale started or got bigger.
class Alerts {
  static const _task = 'check-sales';
  static final _notes = FlutterLocalNotificationsPlugin();

  /// Set by the app: opens what a tapped notification is about (a brand id,
  /// or `deal:<id>` for a saved item).
  static void Function(String payload)? onOpenBrand;

  static Future<void> _initPlugin({bool foreground = false}) =>
      _notes.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
        ),
        onDidReceiveNotificationResponse: foreground
            ? (r) {
                final id = r.payload;
                if (id != null && id.isNotEmpty) onOpenBrand?.call(id);
              }
            : null,
      );

  static Future<void> init() async {
    if (kIsWeb) return;
    await _initPlugin(foreground: true);
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      _task,
      _task,
      frequency: const Duration(hours: 1),
      constraints: Constraints(networkType: NetworkType.connected),
      // update: phones that registered the old 4-hour check switch to hourly
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
    );
    // app was opened by tapping a notification
    final launch = await _notes.getNotificationAppLaunchDetails();
    final id = launch?.notificationResponse?.payload;
    if ((launch?.didNotificationLaunchApp ?? false) &&
        id != null &&
        id.isNotEmpty) {
      Future.delayed(
        const Duration(milliseconds: 800),
        () => onOpenBrand?.call(id),
      );
    }
  }

  static Future<bool> askPermission() async {
    if (kIsWeb) return false;
    return await _notes
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission() ??
        false;
  }

  /// One notification per brand: push messages are tagged with the brand id
  /// and shown with id 0, so using the same tag and id here makes a push alert
  /// and a local alert for the same brand replace each other, never pile up.
  /// Saved-item alerts get their own channel and one notification per item.
  static Future<void> _show(SaleAlert a, {bool record = true}) async {
    final item = a.open.startsWith('deal:');
    await _notes.show(
      id: item ? a.open.hashCode & 0x7fffffff : 0,
      title: a.title,
      body: a.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          item ? 'saved' : 'sales',
          item ? 'Saved item alerts' : 'Sale alerts',
          channelDescription: item
              ? 'When a saved item drops in price, is back in stock or has one size left'
              : 'When a brand you follow starts a sale or cuts prices further',
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_notification',
          color: const Color(0xFFD4246B),
          styleInformation: const DefaultStyleInformation(true, true),
          tag: item ? 'item' : (a.brandId.isEmpty ? 'salemela' : a.brandId),
        ),
      ),
      payload: a.open,
    );
    if (record) await Inbox.add(a.title, a.body, a.open);
  }

  /// Shows a push message that arrived while the app was open.
  static Future<void> showPush(String brandId, String title, String body) =>
      _show(SaleAlert(brandId, title, body));

  /// Creates the "Sale alerts" channel up front, so push messages that arrive
  /// while the app is closed use it (high importance, with sound).
  static Future<void> ensureChannel() async {
    if (kIsWeb) return;
    await _notes
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            'sales',
            'Sale alerts',
            description:
                'When a brand you follow starts a sale or cuts prices further',
            importance: Importance.high,
          ),
        );
  }

  /// Downloads fresh data, notifies about changes, and saves the new snapshot.
  /// With alerts switched off the snapshot is still kept current, so turning
  /// them back on never announces old news.
  static Future<List<SaleAlert>> check({bool notify = true}) async {
    final p = await SharedPreferences.getInstance();
    final on = p.getBool('alertsOn') ?? true;
    final favs = (p.getStringList('favBrands') ?? const []).toSet();

    final r = await http
        .get(Uri.parse('$dataUrl/brands.json'))
        .timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) return [];
    final json = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final brands = (json['brands'] as List).cast<Map<String, dynamic>>();
    // Once the server sends push alerts and this phone is subscribed, this
    // check only keeps its snapshot current, so the same sale isn't announced
    // twice. Without push it alerts as before.
    final viaPush =
        json['push_alerts'] == true && (p.getBool('pushActive') ?? false);

    final old = Map<String, dynamic>.from(
      jsonDecode(p.getString('lastSnapshot') ?? '{}') as Map,
    );
    final msgs = on ? saleChanges(old, brands, favs) : <SaleAlert>[];
    await p.setString('lastSnapshot', jsonEncode(snapshotOf(brands)));

    if (notify && !kIsWeb && !viaPush) {
      for (final a in msgs) {
        await _show(a);
      }
    }
    return msgs;
  }

  /// Asks each brand's site about saved items (up to 30, newest first) and
  /// notifies about price drops, restocks and last sizes. Runs hourly in
  /// the background and when the app opens (at most every 40 minutes).
  static Future<List<SaleAlert>> checkSaved({bool notify = true}) async {
    if (kIsWeb) return [];
    final p = await SharedPreferences.getInstance();
    await p.reload();
    if (!(p.getBool('savedAlertsOn') ?? true)) return [];
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (p.getInt('savedCheckedAt') ?? 0) < 40 * 60000) return [];
    await p.setInt('savedCheckedAt', now);

    final deals = [
      for (final e in (p.getStringList('saved') ?? const <String>[]).take(30))
        Deal.fromJson(jsonDecode(e) as Map<String, dynamic>),
    ];
    if (deals.isEmpty) return [];
    final names = Map<String, String>.from(
      jsonDecode(p.getString('brandNames') ?? '{}') as Map,
    );
    final old = Map<String, dynamic>.from(
      jsonDecode(p.getString('savedState') ?? '{}') as Map,
    );
    final fresh = <String, dynamic>{};
    final out = <SaleAlert>[];
    for (final d in deals) {
      final l = await liveCheck(d, fresh: true);
      if (l == null) {
        // couldn't tell (no network, not a Shopify store): keep what we knew
        if (old[d.id] != null) fresh[d.id] = old[d.id];
        continue;
      }
      final a = itemChange(
        (old[d.id] as Map?)?.cast<String, dynamic>(),
        l,
        d,
        names[d.brand] ?? d.brand,
      );
      if (a != null) out.add(a);
      fresh[d.id] = itemStateOf(l);
    }
    await p.setString('savedState', jsonEncode(fresh));
    if (notify) {
      for (final a in out) {
        await _show(a);
      }
    }
    return out;
  }

  /// Shows a real notification right now, using live data of a followed brand
  /// (or the brand with the biggest sale), so people can see alerts work.
  static Future<bool> sendTest() async {
    if (kIsWeb) return false;
    final allowed = await askPermission();
    final s = Store.i;
    final favs = Prefs.favBrands;
    final pool = s.brands.where((b) => b.hasSale).toList();
    final b =
        pool.where((x) => favs.contains(x.id)).firstOrNull ?? pool.firstOrNull;
    final alert = b == null
        ? const SaleAlert(
            '',
            'Sale Mela alerts are on',
            "You'll be notified when a brand you follow starts a sale.",
          )
        : SaleAlert(
            b.id,
            '${b.name} sale is live!',
            '${plain(b.onSale)} items on sale, up to ${b.maxOff}% off. Tap to see the deals.',
          );
    await _show(alert);
    return allowed;
  }
}

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    // plugins must be registered again in this background isolate
    DartPluginRegistrant.ensureInitialized();
    try {
      await Alerts._initPlugin();
      await Alerts.check();
      await Alerts.checkSaved();
    } catch (_) {
      // no network or data not ready; WorkManager tries again next period
    }
    return true;
  });
}
