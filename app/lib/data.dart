import 'analytics.dart';

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'taste.dart';

/// Where the collector publishes its JSON (GitHub Pages).
/// Override at build time with --dart-define=DATA_URL=...
const String dataUrl = String.fromEnvironment(
  'DATA_URL',
  defaultValue: 'https://masabomair.github.io/pkdeals/data',
);

class Brand {
  final String id, name, domain;
  final int onSale, maxOff, products;
  final String? checked;
  final bool hasLogo;

  /// A brand whose website doesn't allow automated reading: no items, just a
  /// sale status set by hand, and a link to its site.
  final bool manual, saleLive;

  /// The brand's small icon, published with the deal data.
  String get logoUrl => '$dataUrl/logos/$id.png';

  Brand.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      name = j['name'],
      domain = j['domain'],
      onSale = j['on_sale'] ?? 0,
      maxOff = j['max_off'] ?? 0,
      products = j['products'] ?? 0,
      checked = j['checked'],
      hasLogo = j['logo'] == true,
      manual = j['manual'] == true,
      saleLive = j['sale_live'] == true;

  bool get hasSale => onSale > 0 || saleLive;

  /// "1,204 on sale", or for a brand set by hand "Sale live".
  String get saleText => manual ? 'Sale live' : '${plain(onSale)} on sale';

  String get website => 'https://$domain';
}

const _genders = {'W': 'Women', 'M': 'Men', 'K': 'Kids'};

/// Who people shop for: Everyone, Women, Men, Boys, Girls. ("Kids", saved
/// by older versions, still means boys and girls together.)
const whoOptions = ['All', 'Women', 'Men', 'Boys', 'Girls'];
String whoLabel(String g) => g == 'All' ? 'Everyone' : g;

/// Is this deal for that person? Kids' items that aren't clearly for boys or
/// for girls count for both.
bool isFor(Deal d, String who) => switch (who) {
  'All' => true,
  'Boys' => d.gender == 'Kids' && d.kid != 'Girls',
  'Girls' => d.gender == 'Kids' && d.kid != 'Boys',
  _ => d.gender == who,
};

/// Age groups for kids' clothes, in months: [from, to).
const ageBands = <(String, int, int)>[
  ('0–12 months', 0, 12),
  ('1–3 years', 12, 48),
  ('4–6 years', 48, 84),
  ('7–9 years', 84, 120),
  ('10–12 years', 120, 156),
  ('13+ years', 156, 240),
];

final _ageRange = RegExp(r'(\d{1,2})[-/](\d{1,2})-?(y|m)');
final _ageOne = RegExp(r'(\d{1,2})-?(y|m)');
final _agePlus = RegExp(r'^(\d{1,2})\+$');

/// The ages a size label covers, in months, or null: "2-3Y", "6-9 M",
/// "04-05Y", "18/24-M", "4 Y", "3+".
(int, int)? ageOfSize(String size) {
  final s = size
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll(RegExp(r'(years?|yrs?)'), 'y')
      .replaceAll(RegExp(r'(months?|mths?)'), 'm');
  final r = _ageRange.firstMatch(s);
  if (r != null) {
    final a = int.parse(r[1]!), b = int.parse(r[2]!);
    return r[3] == 'y' ? (a * 12, b * 12 + 11) : (a, b);
  }
  final one = _ageOne.firstMatch(s);
  if (one != null) {
    final a = int.parse(one[1]!);
    return one[2] == 'y' ? (a * 12, a * 12 + 11) : (a, a);
  }
  final plus = _agePlus.firstMatch(s);
  if (plus != null) {
    final a = int.parse(plus[1]!);
    return (a * 12, a * 12 + 23);
  }
  return null;
}

/// Which [ageBands] a kids' item fits, from its sizes in stock.
Set<int> ageBandsOf(List<String> sizes) {
  final out = <int>{};
  for (final s in sizes) {
    final a = ageOfSize(s);
    if (a == null) continue;
    for (var i = 0; i < ageBands.length; i++) {
      if (a.$1 < ageBands[i].$3 && a.$2 >= ageBands[i].$2) out.add(i);
    }
  }
  return out;
}

class Deal {
  final String id, brand, title, url, gender, category;
  final String? image, kind, fabric;
  final int price, was, off;
  final int? pieces, firstSeen;
  final List<String> colors, sizes;

  /// How many sizes the item comes in, sold out or not (0 = unknown).
  final int sizeTotal;

  /// Minute (since epoch) the deal first appeared, for "Just dropped".
  final int? seenMin;

  /// What the price history says: kind ('x' old price raised, 'r' real
  /// discount, 'd' dropped further, 'l' lowest seen) and a price in rupees.
  final String? checkKind;
  final int? checkPrice;

  /// For kids' items: 'Boys', 'Girls', or null (both / not said).
  final String? kid;

  /// Age groups this kids' item comes in (indexes into [ageBands]).
  late final Set<int> ages = gender == 'Kids' ? ageBandsOf(sizes) : const {};

  /// "Women", "Men", "Boys", "Girls" or "Kids".
  String get forLabel => kid ?? gender;

  Deal({
    required this.id,
    required this.brand,
    required this.title,
    required this.url,
    required this.gender,
    required this.category,
    this.image,
    this.kind,
    this.fabric,
    required this.price,
    required this.was,
    required this.off,
    this.pieces,
    this.firstSeen,
    this.colors = const [],
    this.sizes = const [],
    this.sizeTotal = 0,
    this.seenMin,
    this.checkKind,
    this.checkPrice,
    this.kid,
  });

  /// Few sizes left of several: "Last size" / "2 sizes left".
  bool get lowStock => sizeTotal >= 3 && sizes.isNotEmpty && sizes.length <= 2;
  String get stockTag => sizes.length == 1 ? 'LAST SIZE' : '2 SIZES LEFT';

  /// Minutes since the deal appeared (null when unknown).
  int? get minutesAgo => seenMin == null
      ? null
      : DateTime.now().millisecondsSinceEpoch ~/ 60000 - seenMin!;

  /// Went on sale in the last 3 hours.
  bool get justDropped => (minutesAgo ?? 9999) < 180;

  int get saving => was - price;

  /// First seen in the last 24 hours (hours since epoch, set by the collector).
  bool get isNew {
    if (firstSeen == null) return false;
    final nowHour = DateTime.now().millisecondsSinceEpoch ~/ 3600000;
    return nowHour - firstSeen! < 24;
  }

  bool get isClothing =>
      category == 'Ready to Wear' || category == 'Unstitched';

  Map<String, dynamic> toJson() => {
    'id': id,
    'brand': brand,
    'title': title,
    'url': url,
    'gender': gender,
    'category': category,
    'image': image,
    'kind': kind,
    'fabric': fabric,
    'price': price,
    'was': was,
    'off': off,
    'pieces': pieces,
    'first_seen': firstSeen,
    'colors': colors,
    'sizes': sizes,
    'size_total': sizeTotal,
    'seen_min': seenMin,
    if (checkKind != null) 'check': [checkKind, checkPrice],
    'kid': kid,
  };

  factory Deal.fromJson(Map<String, dynamic> j) => Deal(
    id: j['id'],
    brand: j['brand'],
    title: j['title'],
    url: j['url'],
    gender: j['gender'] ?? 'Women',
    category: j['category'] ?? 'Ready to Wear',
    image: j['image'],
    kind: j['kind'],
    fabric: j['fabric'],
    price: j['price'],
    was: j['was'],
    off: j['off'],
    pieces: j['pieces'],
    firstSeen: j['first_seen'],
    colors: List<String>.from(j['colors'] ?? const []),
    sizes: List<String>.from(j['sizes'] ?? const []),
    sizeTotal: j['size_total'] ?? 0,
    seenMin: j['seen_min'],
    checkKind: (j['check'] as List?)?.first as String?,
    checkPrice: (j['check'] as List?)?.last as int?,
    kid: j['kid'] as String?,
  );
}

List<Deal> _parseAll(Map<String, Object> args) {
  final j = jsonDecode(args['body'] as String) as Map<String, dynamic>;
  final domains = Map<String, String>.from(args['domains'] as Map);
  final cols = List<String>.from(j['cols']);
  int c(String n) => cols.indexOf(n);
  final iId = c('id'),
      iBrand = c('brand'),
      iTitle = c('title'),
      iPath = c('path'),
      iImg = c('image'),
      iPrice = c('price'),
      iWas = c('was'),
      iOff = c('off'),
      iG = c('gender'),
      iCat = c('category'),
      iKind = c('kind'),
      iPcs = c('pieces'),
      iFab = c('fabric'),
      iCol = c('colors'),
      iSz = c('sizes'),
      iSeen = c('first_seen'),
      iSzT = c('size_total'),
      iMin = c('seen_min'),
      iChk = c('check'),
      iKid = c('kid');
  final out = <Deal>[];
  for (final r in (j['rows'] as List)) {
    final row = r as List;
    final brand = row[iBrand] as String;
    final path = row[iPath] as String;
    out.add(
      Deal(
        id: '$brand-${row[iId]}',
        brand: brand,
        title: row[iTitle] as String,
        url: path.startsWith('http')
            ? path
            : 'https://${domains[brand] ?? ''}$path',
        image: row[iImg] as String?,
        price: row[iPrice] as int,
        was: row[iWas] as int,
        off: row[iOff] as int,
        gender: _genders[row[iG]] ?? 'Women',
        category: row[iCat] as String,
        kind: row[iKind] as String?,
        pieces: row[iPcs] as int?,
        fabric: row[iFab] as String?,
        colors: List<String>.from(row[iCol] as List),
        sizes: List<String>.from(row[iSz] as List),
        firstSeen: iSeen >= 0 ? row[iSeen] as int? : null,
        sizeTotal: iSzT >= 0 ? (row[iSzT] as int? ?? 0) : 0,
        seenMin: iMin >= 0 ? row[iMin] as int? : null,
        checkKind: iChk >= 0 ? (row[iChk] as List?)?.first as String? : null,
        checkPrice: iChk >= 0 ? (row[iChk] as List?)?.last as int? : null,
        kid: iKid >= 0 ? const {'B': 'Boys', 'G': 'Girls'}[row[iKid]] : null,
      ),
    );
  }
  return out;
}

/// All app data: brands and every deal, loaded once and shared by screens.
class Store extends ChangeNotifier {
  static final Store i = Store._();
  Store._();

  List<Brand> brands = [];
  List<Deal> deals = [];
  Map<String, Brand> brandById = {};
  Map<String, Deal> dealById = {};
  DateTime? updated;
  bool loading = false;
  Object? error;
  bool serverError = false;

  Future<Map<String, dynamic>> _get(String path) async {
    final r = await http
        .get(Uri.parse('$dataUrl/$path'))
        .timeout(const Duration(seconds: 60));
    if (r.statusCode != 200) {
      serverError = true;
      throw Exception('Server returned ${r.statusCode}');
    }
    return {'body': utf8.decode(r.bodyBytes)};
  }

  /// Shows the deals from the last visit at once (phone only), then
  /// downloads fresh ones and swaps them in. Sold-out items disappear with
  /// the fresh data, and every product is checked live when opened.
  Future<void> load() async {
    if (loading) return;
    loading = true;
    error = null;
    serverError = false;
    if (deals.isEmpty && !kIsWeb) {
      final saved = await _readSaved();
      if (saved != null) {
        try {
          await _apply(saved.$1, saved.$2);
        } catch (_) {} // a damaged copy: just wait for the download
      }
    }
    notifyListeners();
    try {
      final brandsBody = (await _get('brands.json'))['body'] as String;
      final allBody = (await _get('all.json'))['body'] as String;
      await _apply(brandsBody, allBody);
      if (!kIsWeb) _save(brandsBody, allBody);
    } catch (e) {
      // offline with a saved copy on screen: keep showing it quietly
      if (deals.isEmpty) error = e;
    }
    loading = false;
    notifyListeners();
  }

  Future<void> _apply(String brandsBody, String allBody) async {
    final b = jsonDecode(brandsBody) as Map<String, dynamic>;
    final list = (b['brands'] as List).map((e) => Brand.fromJson(e)).toList()
      ..sort((a, b) => b.onSale.compareTo(a.onSale));
    final domains = {for (final x in list) x.id: x.domain};
    final parsed = await compute(_parseAll, {
      'body': allBody,
      'domains': domains,
    });
    brands = list;
    brandById = {for (final x in list) x.id: x};
    deals = parsed;
    dealById = {for (final d in parsed) d.id: d};
    updated = DateTime.tryParse(b['generated'] ?? '');
    // the background check names brands in saved-item alerts
    SharedPreferences.getInstance().then(
      (p) => p.setString(
        'brandNames',
        jsonEncode({for (final x in list) x.id: x.name}),
      ),
    );
  }

  // ---- the copy kept on the phone (two files in the app's own folder)

  static Future<Directory> _dir() async =>
      Directory('${(await getApplicationSupportDirectory()).path}/deals');

  Future<(String, String)?> _readSaved() async {
    try {
      final d = await _dir();
      final b = File('${d.path}/brands.json'), a = File('${d.path}/all.json');
      if (!await b.exists() || !await a.exists()) return null;
      return (await b.readAsString(), await a.readAsString());
    } catch (_) {
      return null;
    }
  }

  /// Written to temporary files first, then renamed, so a half-written copy
  /// is never read.
  Future<void> _save(String brandsBody, String allBody) async {
    try {
      final d = await _dir();
      await d.create(recursive: true);
      for (final (name, body) in [
        ('all.json', allBody),
        ('brands.json', brandsBody),
      ]) {
        final tmp = File('${d.path}/$name.tmp');
        await tmp.writeAsString(body, flush: true);
        await tmp.rename('${d.path}/$name');
      }
    } catch (e) {
      debugPrint('saving deals failed: $e');
    }
  }

  String brandName(String id) => brandById[id]?.name ?? id;

  /// Drops a deal that the brand's site says is sold out or full price.
  void markGone(String id) {
    if (!dealById.containsKey(id)) return;
    deals = deals.where((d) => d.id != id).toList();
    dealById.remove(id);
    notifyListeners();
  }
}

/// Favourite brands, saved items and settings, kept on the phone.
class Prefs {
  static late SharedPreferences _p;
  static Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    // people who used the app before first-run setup existed skip it, but
    // not someone who started setup and closed the app halfway: their data
    // (deals loaded during setup) looks the same, so setup marks itself
    if (!_p.containsKey('onboarded') &&
        !_p.containsKey('setupStarted') &&
        (_p.containsKey('lastSnapshot') ||
            _p.containsKey('saved') ||
            _p.containsKey('favBrands'))) {
      await _p.setBool('onboarded', true);
    }
    if (!onboarded) await _p.setBool('setupStarted', true);
  }

  /// First-run setup finished (or skipped).
  static bool get onboarded => _p.getBool('onboarded') ?? false;
  static Future<void> setOnboarded() => _p.setBool('onboarded', true);

  /// Price-drop / back-in-stock / last-size alerts for saved items.
  static bool get savedAlertsOn => _p.getBool('savedAlertsOn') ?? true;
  static Future<void> setSavedAlertsOn(bool v) =>
      _p.setBool('savedAlertsOn', v);

  /// Guest reset: saved items, followed brands, what the alert checks
  /// remember, and recent searches.
  static Future<void> resetGuestData() async {
    for (final k in ['savedState', 'recent', 'inbox']) {
      await _p.remove(k);
    }
    await clearAccountData();
  }

  static Future<void> clearRecentSearches() => _p.remove('recent');

  static Set<String> get favBrands =>
      (_p.getStringList('favBrands') ?? const []).toSet();
  static Future<void> toggleFavBrand(String id) async {
    final s = favBrands;
    if (s.contains(id)) {
      s.remove(id);
    } else {
      s.add(id);
      Taste.followed(id); // following a brand says something about taste
      Track.event('brand_follow', {'brand': id});
    }
    await _p.setStringList('favBrands', s.toList());
    onChanged?.call();
  }

  /// Called after saved items or brand alerts change (the account syncs them).
  static void Function()? onChanged;

  static List<Map<String, dynamic>> get savedJson =>
      (_p.getStringList('saved') ?? const [])
          .map((e) => jsonDecode(e) as Map<String, dynamic>)
          .toList();

  /// On sign-out: remove the account's saved items and followed brands from
  /// this phone (they stay in the account and come back on sign-in), so the
  /// next person using the phone doesn't see them or get their alerts.
  static Future<void> clearAccountData() async {
    await _p.remove('saved');
    await _p.remove('favBrands');
    onChanged?.call(); // unsubscribes the push topics
  }

  /// Adds what the account has to what this device has (nothing is removed).
  static Future<void> mergeFromAccount(
    List<Map<String, dynamic>> saved,
    List<String> favs,
  ) async {
    final local = _p.getStringList('saved') ?? [];
    final ids = savedJson.map((e) => e['id']).toSet();
    for (final d in saved) {
      if (d['id'] != null && !ids.contains(d['id'])) local.add(jsonEncode(d));
    }
    await _p.setStringList('saved', local);
    await _p.setStringList('favBrands', {...favBrands, ...favs}.toList());
  }

  static List<Deal> get saved => (_p.getStringList('saved') ?? const [])
      .map((e) => Deal.fromJson(jsonDecode(e) as Map<String, dynamic>))
      .toList();
  static bool isSaved(String id) => (_p.getStringList('saved') ?? const []).any(
    (e) => e.contains('"id":"$id"'),
  );
  static Future<void> toggleSaved(Deal d) async {
    final list = _p.getStringList('saved') ?? [];
    final i = list.indexWhere((e) => e.contains('"id":"${d.id}"'));
    if (i >= 0) {
      list.removeAt(i);
    } else {
      list.insert(0, jsonEncode(d.toJson()));
      Taste.saved(d); // saving says the most about taste
      Track.event('save_item', {'brand': d.brand});
    }
    await _p.setStringList('saved', list);
    onChanged?.call();
  }

  static bool get alertsOn => _p.getBool('alertsOn') ?? true;
  static Future<void> setAlertsOn(bool v) async {
    await _p.setBool('alertsOn', v);
    onChanged?.call();
  }

  /// 'system', 'light' or 'dark'
  static String get theme => _p.getString('theme') ?? 'system';
  static Future<void> setTheme(String t) => _p.setString('theme', t);

  static String get gender => _p.getString('gender') ?? 'All';
  static Future<void> setGender(String g) => _p.setString('gender', g);
}

// ---------------------------------------------------------------- filters

enum SortBy { forYou, off, saving, low, high, newest }

const sortLabels = {
  SortBy.forYou: 'For you',
  SortBy.off: 'Biggest discount',
  SortBy.saving: 'Most money saved',
  SortBy.low: 'Price: low to high',
  SortBy.high: 'Price: high to low',
  SortBy.newest: 'Newest first',
};

/// Price steps for the range slider (last step means "and above").
const priceSteps = [
  0,
  500,
  1000,
  1500,
  2000,
  3000,
  4000,
  5000,
  7000,
  10000,
  15000,
  20000,
  30000,
  50000,
];

class Filters {
  String gender = 'All';
  String query = '';
  String? brand; // fixed brand (brand page)
  Set<String> types = {}; // empty = clothes (Ready to Wear + Unstitched)
  Set<String> kinds = {};
  Set<int> pieces = {};
  Set<String> fabrics = {};
  Set<String> colors = {};
  Set<String> brands = {};
  int minStep = 0, maxStep = priceSteps.length - 1;
  int minOff = 0;
  bool newOnly = false;
  bool lastChance = false;

  /// Exact price limits in rupees (from the assistant: "under 3,000").
  int? priceMin, priceMax;

  /// Kids' age groups (indexes into [ageBands]).
  Set<int> ages = {};
  SortBy sort = SortBy.off;

  Filters copy() => Filters()
    ..gender = gender
    ..query = query
    ..brand = brand
    ..types = {...types}
    ..kinds = {...kinds}
    ..pieces = {...pieces}
    ..fabrics = {...fabrics}
    ..colors = {...colors}
    ..brands = {...brands}
    ..minStep = minStep
    ..maxStep = maxStep
    ..minOff = minOff
    ..newOnly = newOnly
    ..lastChance = lastChance
    ..priceMin = priceMin
    ..priceMax = priceMax
    ..ages = {...ages}
    ..sort = sort;

  /// Number of sheet filters in use (not gender, search or sort).
  int get count =>
      (types.isNotEmpty ? 1 : 0) +
      (kinds.isNotEmpty ? 1 : 0) +
      (pieces.isNotEmpty ? 1 : 0) +
      (fabrics.isNotEmpty ? 1 : 0) +
      (colors.isNotEmpty ? 1 : 0) +
      (brands.isNotEmpty ? 1 : 0) +
      (minStep > 0 || maxStep < priceSteps.length - 1 ? 1 : 0) +
      (minOff > 0 ? 1 : 0) +
      (newOnly ? 1 : 0) +
      (lastChance ? 1 : 0) +
      (priceMin != null || priceMax != null ? 1 : 0) +
      (ages.isNotEmpty ? 1 : 0);

  void clearSheet() {
    types = {};
    kinds = {};
    pieces = {};
    fabrics = {};
    colors = {};
    brands = {};
    minStep = 0;
    maxStep = priceSteps.length - 1;
    minOff = 0;
    newOnly = false;
    lastChance = false;
    priceMin = priceMax = null;
    ages = {};
  }

  bool matches(Deal d, {bool ignorePrice = false}) {
    if (brand != null && d.brand != brand) return false;
    if (!isFor(d, gender)) return false;
    if (ages.isNotEmpty && !d.ages.any(ages.contains)) return false;
    if (types.isEmpty ? !d.isClothing : !types.contains(d.category))
      return false;
    if (kinds.isNotEmpty && !kinds.contains(d.kind)) return false;
    if (pieces.isNotEmpty && !pieces.contains(d.pieces)) return false;
    if (fabrics.isNotEmpty && !fabrics.contains(d.fabric)) return false;
    if (colors.isNotEmpty && !d.colors.any(colors.contains)) return false;
    if (brands.isNotEmpty && !brands.contains(d.brand)) return false;
    if (d.off < minOff) return false;
    if (newOnly && !d.isNew) return false;
    if (lastChance && !d.lowStock) return false;
    if (!ignorePrice) {
      if (priceMin != null && d.price < priceMin!) return false;
      if (priceMax != null && d.price > priceMax!) return false;
      if (d.price < priceSteps[minStep]) return false;
      if (maxStep < priceSteps.length - 1 && d.price > priceSteps[maxStep])
        return false;
    }
    if (query.isNotEmpty) {
      final hay =
          '${d.title} ${d.fabric ?? ''} ${d.kind ?? ''} ${Store.i.brandName(d.brand)}'
              .toLowerCase();
      for (final w in query.toLowerCase().split(RegExp(r'\s+'))) {
        if (w.isNotEmpty && !hay.contains(w)) return false;
      }
    }
    return true;
  }

  List<Deal> apply(List<Deal> all) {
    final out = all.where(matches).toList();
    switch (sort) {
      case SortBy.forYou:
        final rank = {for (final d in out) d.id: Taste.rank(d)};
        out.sort((a, b) => rank[b.id]!.compareTo(rank[a.id]!));
      case SortBy.saving:
        out.sort((a, b) => b.saving.compareTo(a.saving));
      case SortBy.low:
        out.sort((a, b) => a.price.compareTo(b.price));
      case SortBy.high:
        out.sort((a, b) => b.price.compareTo(a.price));
      case SortBy.newest:
        // minute precision where known, else the hour
        out.sort(
          (a, b) => (b.seenMin ?? (b.firstSeen ?? 0) * 60).compareTo(
            a.seenMin ?? (a.firstSeen ?? 0) * 60,
          ),
        );
      case SortBy.off:
        out.sort(
          (a, b) => b.off != a.off
              ? b.off.compareTo(a.off)
              : b.saving.compareTo(a.saving),
        );
    }
    return out;
  }
}

String rupees(int v) {
  final s = v.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return 'Rs $b';
}

String plain(int v) => rupees(v).substring(3);

String ago(DateTime? t) {
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}
