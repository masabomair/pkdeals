import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';

/// What one person likes, learned on the phone from swipes, saves, opened
/// products and followed brands. Each deal is described by a few features
/// (gender, pret/unstitched, kind, fabric, brand, price band, colours) and
/// each feature has a weight; a deal's score is the sum of its weights.
/// Nothing leaves the phone except, when signed in, the weights themselves
/// (so taste follows the account).
class Taste {
  static late SharedPreferences _p;
  static Map<String, double> _w = {};
  static int _signals = 0;

  static Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    _load(_p.getString('taste'));
  }

  static void _load(String? raw) {
    _w = {};
    _signals = 0;
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _w = (j['w'] as Map).map(
        (k, v) => MapEntry(k as String, (v as num).toDouble()),
      );
      _signals = j['n'] as int? ?? 0;
    } catch (_) {}
  }

  static String get raw => jsonEncode({'w': _w, 'n': _signals});

  /// Enough signals to order Home by taste.
  static bool get ready => _signals >= 4;

  /// Called after taste changes (the account saves it).
  static void Function()? onChanged;

  static Timer? _sync;

  /// Saved on the phone at once; sent to the account at most every few
  /// seconds (a deck of swipes is one write, not ten).
  static Future<void> _save() async {
    await _p.setString('taste', raw);
    _sync?.cancel();
    _sync = Timer(const Duration(seconds: 6), () => onChanged?.call());
  }

  /// From the account: used when this phone has learned less.
  static Future<void> mergeFromAccount(String? remote) async {
    if (remote == null) return;
    final mine = _signals;
    final before = raw;
    _load(remote);
    if (_signals < mine) {
      _load(before);
      return;
    }
    await _p.setString('taste', raw);
  }

  static Future<void> clear() async {
    _w = {};
    _signals = 0;
    await _p.remove('taste');
    await _p.remove('swiped');
    await _p.remove('deckDay');
  }

  // ---------------------------------------------------------------- features

  static int _band(int price) => price < 2000
      ? 0
      : price < 4000
      ? 1
      : price < 7000
      ? 2
      : price < 12000
      ? 3
      : price < 20000
      ? 4
      : 5;

  static List<String> features(Deal d) => [
    'g:${d.gender}',
    'c:${d.category}',
    if (d.kind != null) 'k:${d.kind}',
    if (d.fabric != null) 'f:${d.fabric}',
    if (d.pieces != null) 'n:${d.pieces}',
    'b:${d.brand}',
    'p:${_band(d.price)}',
    for (final c in d.colors.take(2)) 'o:$c',
  ];

  static Future<void> _learn(Deal d, double amount, {bool count = true}) async {
    for (final f in features(d)) {
      // gender and price band say the most about what someone shops for
      final k = f.startsWith('g:') || f.startsWith('p:') ? 1.5 : 1.0;
      _w[f] = ((_w[f] ?? 0) + amount * k).clamp(-6.0, 6.0);
    }
    if (count) _signals++;
    await _save();
  }

  /// Swipe right.
  static Future<void> like(Deal d) => _learn(d, 1);

  /// Swipe left.
  static Future<void> nope(Deal d) => _learn(d, -0.6);

  /// Saved with the heart (in the deck or anywhere in the app).
  static Future<void> saved(Deal d) => _learn(d, 1.4);

  /// Opened a product: a small hint.
  static Future<void> opened(Deal d) => _learn(d, .25, count: false);

  /// Followed a brand.
  static Future<void> followed(String brandId) async {
    _w['b:$brandId'] = ((_w['b:$brandId'] ?? 0) + 1.5).clamp(-6.0, 6.0);
    await _save();
  }

  /// How well a deal fits, from -1 (not at all) to 1 (very well).
  static double score(Deal d) {
    var s = 0.0;
    for (final f in features(d)) {
      s += _w[f] ?? 0;
    }
    return s / (4 + s.abs());
  }

  /// "For you" order: taste first, discount second.
  static double rank(Deal d) => score(d) * .65 + d.off / 100 * .35;

  /// The strongest likes, for "tuned to you" (e.g. Women, Lawn, Unstitched).
  static List<String> topLikes({int n = 4}) {
    final e = _w.entries.where((e) => e.value > .8).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final x in e.take(n))
        x.key.startsWith('b:')
            ? Store.i.brandName(x.key.substring(2))
            : x.key.startsWith('p:')
            ? _bandLabel(int.parse(x.key.substring(2)))
            : x.key.startsWith('n:')
            ? '${x.key.substring(2)} Piece'
            : x.key.substring(2),
    ];
  }

  static String _bandLabel(int b) => const [
    'Under Rs 2,000',
    'Rs 2–4k',
    'Rs 4–7k',
    'Rs 7–12k',
    'Rs 12–20k',
    'Over Rs 20k',
  ][b];

  // ---------------------------------------------------------------- decks

  static Set<String> get _swiped => (_p.getStringList('swiped') ?? []).toSet();

  static Future<void> markSwiped(Deal d) async {
    final l = _p.getStringList('swiped') ?? [];
    l.add(d.id);
    await _p.setStringList(
      'swiped',
      l.length > 600 ? l.sublist(l.length - 600) : l,
    );
  }

  static String get _today {
    final n = DateTime.now();
    return '${n.year}-${n.month}-${n.day}';
  }

  /// Today's picks already swiped.
  static bool get doneToday => _p.getString('deckDay') == _today;
  static Future<void> markDoneToday() => _p.setString('deckDay', _today);

  static final _rnd = Random();

  static bool _good(Deal d, String gender) =>
      d.isClothing &&
      d.image != null &&
      d.off >= 20 &&
      (gender == 'All' || d.gender == gender);

  /// First deck: 10 deals that are as different from each other as possible
  /// (type, kind, fabric, price band, brand), so a few swipes teach a lot.
  static List<Deal> starterDeck(List<Deal> all, String gender, {int n = 10}) {
    // a fresh random draw for every person, every time, from every deal
    // that fits (not just the biggest discounts)
    final top = all.where((d) => _good(d, gender)).toList()..shuffle(_rnd);
    final out = <Deal>[];
    final usedBrands = <String>{}, usedKeys = <String>{};
    final genders = gender == 'All'
        ? ['Women', 'Women', 'Men', 'Women', 'Kids', 'Men']
        : [gender];
    // pass 0: new brand, new style mix and the gender's turn;
    // pass 1: at least a new brand; pass 2: anything left
    for (var pass = 0; pass < 3 && out.length < n; pass++) {
      for (final d in top) {
        if (out.length >= n) break;
        final key = '${d.category}|${d.kind}|${d.fabric}|${_band(d.price)}';
        final wantGender = genders[out.length % genders.length];
        if (pass < 2 && usedBrands.contains(d.brand)) continue;
        if (pass == 0 && (usedKeys.contains(key) || d.gender != wantGender)) {
          continue;
        }
        if (out.contains(d)) continue;
        out.add(d);
        usedBrands.add(d.brand);
        usedKeys.add(key);
      }
    }
    return out;
  }

  /// Daily deck: the best-fitting deals not swiped before, plus two
  /// wildcards from the biggest discounts so taste doesn't get stuck.
  static List<Deal> dailyDeck(List<Deal> all, String gender, {int n = 10}) {
    if (!ready) return starterDeck(all, gender, n: n);
    final seen = _swiped;
    final pool = all.where((d) => _good(d, gender) && !seen.contains(d.id));
    // random picks from the best 200 fits, so two people with the same taste
    // (or the same person twice) never get the same deck
    final ranked =
        (pool.toList()..sort((a, b) => rank(b).compareTo(rank(a))))
            .take(200)
            .toList()
          ..shuffle(_rnd);
    final out = <Deal>[];
    final perBrand = <String, int>{};
    for (final d in ranked) {
      if (out.length >= n - 2) break;
      if ((perBrand[d.brand] ?? 0) >= 2) continue; // variety
      perBrand[d.brand] = (perBrand[d.brand] ?? 0) + 1;
      out.add(d);
    }
    // two wildcards from anything at all, so taste never gets stuck
    final wild = pool.where((d) => !out.contains(d)).toList();
    for (var i = 0; i < 2 && wild.isNotEmpty; i++) {
      out.insert(
        _rnd.nextInt(out.length + 1),
        wild.removeAt(_rnd.nextInt(wild.length)),
      );
    }
    return out;
  }
}
