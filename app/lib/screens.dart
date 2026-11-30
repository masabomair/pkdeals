import 'feedback.dart';
import 'analytics.dart';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'dart:async';
import 'dart:math' show min;

import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'account.dart';
import 'alerts.dart';
import 'assistant_screen.dart';
import 'auth_ui.dart';
import 'data.dart';
import 'search.dart';
import 'swipe.dart';
import 'taste.dart';
import 'inbox.dart';
import 'inbox_screen.dart';
import 'onboarding.dart';
import 'open.dart' show openBrand, openBrandSite;
import 'report.dart' show contactEmail;
import 'ui.dart';

// ---------------------------------------------------------------- deals (home + brand page)

class _Tile {
  final String label;
  final bool Function(Filters) isOn;
  final void Function(Filters, bool) set;
  const _Tile(this.label, this.isOn, this.set);
}

void _setIn<T>(Set<T> s, T v, bool on) => on ? s.add(v) : s.remove(v);

const _shortSort = {
  SortBy.forYou: 'For you',
  SortBy.off: 'Discount',
  SortBy.saving: 'Most saved',
  SortBy.low: 'Price: low',
  SortBy.high: 'Price: high',
  SortBy.newest: 'Newest',
};

final _tiles = <_Tile>[
  _Tile('Last chance', (f) => f.lastChance, (f, on) => f.lastChance = on),
  _Tile('New today', (f) => f.newOnly, (f, on) => f.newOnly = on),
  _Tile(
    'Lawn',
    (f) => f.fabrics.contains('Lawn'),
    (f, on) => _setIn(f.fabrics, 'Lawn', on),
  ),
  _Tile(
    'Khaddar',
    (f) => f.fabrics.contains('Khaddar'),
    (f, on) => _setIn(f.fabrics, 'Khaddar', on),
  ),
  _Tile(
    'Pret',
    (f) => f.types.contains('Ready to Wear'),
    (f, on) => _setIn(f.types, 'Ready to Wear', on),
  ),
  _Tile(
    'Unstitched',
    (f) => f.types.contains('Unstitched'),
    (f, on) => _setIn(f.types, 'Unstitched', on),
  ),
  _Tile(
    '3 Piece',
    (f) => f.pieces.contains(3),
    (f, on) => _setIn(f.pieces, 3, on),
  ),
  _Tile(
    'Kurtas & Tops',
    (f) => f.kinds.contains('Shirts & Tops'),
    (f, on) => _setIn(f.kinds, 'Shirts & Tops', on),
  ),
  _Tile(
    'Bottoms',
    (f) => f.kinds.contains('Bottoms'),
    (f, on) => _setIn(f.kinds, 'Bottoms', on),
  ),
  _Tile(
    'Under Rs 2,000',
    (f) => f.maxStep == 4 && f.minStep == 0,
    (f, on) => f.maxStep = on ? 4 : priceSteps.length - 1,
  ),
  _Tile(
    'Cambric',
    (f) => f.fabrics.contains('Cambric'),
    (f, on) => _setIn(f.fabrics, 'Cambric', on),
  ),
];

class DealsScreen extends StatefulWidget {
  final Brand? brand;
  final VoidCallback? onAlerts;
  const DealsScreen({super.key, this.brand, this.onAlerts});
  @override
  State<DealsScreen> createState() => _DealsScreenState();
}

class _DealsScreenState extends State<DealsScreen> {
  late final Filters f = Filters()
    ..gender = widget.brand == null ? Prefs.gender : 'All'
    ..brand = widget.brand?.id
    // each person's Home in their own order, once the app knows their taste
    ..sort = widget.brand == null && Taste.ready ? SortBy.forYou : SortBy.off;
  List<Deal>? _deck; // today's picks (built once)
  bool _droppedOpen = false; // "Just dropped" starts closed
  final _search = TextEditingController();
  Timer? _debounce;
  int _limit = 60;
  List<Deal> _results = [];
  int _dataVersion = -1;
  int _filterVersion = 0, _builtFilterVersion = -1;

  bool get _home => widget.brand == null;

  @override
  void initState() {
    super.initState();
    Store.i.addListener(_onStore);
  }

  @override
  void dispose() {
    Store.i.removeListener(_onStore);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onStore() => setState(() {});

  void _changed() => setState(() {
    _filterVersion++;
    _limit = 60;
  });

  List<Deal> get results {
    final v = identityHashCode(Store.i.deals);
    if (v != _dataVersion || _builtFilterVersion != _filterVersion) {
      _results = f.apply(Store.i.deals);
      _dataVersion = v;
      _builtFilterVersion = _filterVersion;
    }
    return _results;
  }

  Future<void> _openFilters() async {
    final pool = Store.i.deals;
    final res = await showFilters(context, f, pool);
    if (res == null) return;
    f
      ..types = res.types
      ..kinds = res.kinds
      ..pieces = res.pieces
      ..fabrics = res.fabrics
      ..colors = res.colors
      ..brands = res.brands
      ..minStep = res.minStep
      ..maxStep = res.maxStep
      ..minOff = res.minOff
      ..newOnly = res.newOnly
      ..lastChance = res.lastChance
      ..priceMin = res.priceMin
      ..priceMax = res.priceMax
      ..ages = res.ages;
    Track.event('filters', {'count': f.count});
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    final s = Store.i;
    final list = results;
    final browsing = _home && f.query.isEmpty && f.count == 0;
    final live = s.brands.where((b) => b.hasSale).toList();
    // went on sale in the last 3 hours, newest first (Home only)
    final dropped = browsing
        ? (s.deals
              .where((d) => d.justDropped && d.isClothing && isFor(d, f.gender))
              .toList()
            ..sort((a, b) => (b.seenMin ?? 0).compareTo(a.seenMin ?? 0)))
        : const <Deal>[];

    return Scaffold(
      // the free shopping assistant
      floatingActionButton: _home
          ? FloatingActionButton.extended(
              heroTag: 'ask',
              backgroundColor: r.pink,
              foregroundColor: Colors.white,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AssistantScreen()),
              ),
              icon: const Icon(Icons.auto_awesome),
              label: const Text(
                'Ask',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            )
          : null,
      body: Centered(
        child: RefreshIndicator(
          color: r.pink,
          onRefresh: s.load,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 1200 && _limit < list.length)
                setState(() => _limit += 60);
              return false;
            },
            child: CustomScrollView(
              slivers: [
                // one compact bar: icon, search, filters, bell; the chip row
                // (gender + quick picks) is pinned under it while scrolling
                SliverAppBar(
                  pinned: true,
                  toolbarHeight: 62,
                  backgroundColor: r.bg,
                  surfaceTintColor: Colors.transparent,
                  titleSpacing: _home ? 12 : 0,
                  title: Row(
                    children: [
                      if (_home)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: Image.asset(
                            'assets/icon/rounded.png',
                            width: 36,
                            height: 36,
                          ),
                        )
                      else
                        Monogram(
                          widget.brand!.id,
                          widget.brand!.name,
                          size: 32,
                        ),
                      const SizedBox(width: 10),
                      Expanded(child: _searchField(r, s)),
                    ],
                  ),
                  actions: [
                    _filterButton(r, s),
                    if (_home)
                      const InboxBell()
                    else
                      IconButton(
                        tooltip: 'Open ${widget.brand!.name} website',
                        onPressed: () => launchUrl(
                          Uri.parse('https://${widget.brand!.domain}'),
                          mode: LaunchMode.externalApplication,
                        ),
                        icon: Icon(Icons.open_in_new, color: r.ink),
                      ),
                    const SizedBox(width: 4),
                  ],
                  bottom: PreferredSize(
                    preferredSize: const Size.fromHeight(46),
                    child: _chipsRow(r),
                  ),
                ),
                if (browsing && live.isNotEmpty)
                  SliverToBoxAdapter(child: _brandStrip(r, live)),
                if (browsing && s.deals.isNotEmpty && !Taste.doneToday)
                  SliverToBoxAdapter(child: _picksCard(r)),
                if (dropped.isNotEmpty)
                  SliverToBoxAdapter(child: _justDropped(r, dropped)),
                SliverToBoxAdapter(child: _resultsHead(r, list.length)),
                if (s.deals.isEmpty && s.loading)
                  const DealGridSkeleton()
                else if (s.deals.isEmpty && s.error != null)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _errorView(r, s),
                  )
                else if (list.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _emptyView(r),
                  )
                else
                  DealGrid(deals: list, limit: _limit, showBrand: _home),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _searchField(RC r, Store s) => SizedBox(
    height: 44,
    // tapping opens the search screen with suggestions as you type
    child: TextField(
      controller: _search,
      readOnly: true,
      onTap: _openSearch,
      style: TextStyle(fontSize: 15, color: r.ink),
      decoration: InputDecoration(
        isDense: true,
        hintText: _home
            ? (s.deals.isEmpty
                  ? 'Search deals'
                  : 'Search ${plain(s.deals.length)} deals')
            : 'Search ${widget.brand!.name}',
        hintStyle: TextStyle(color: r.muted, fontSize: 15),
        prefixIcon: Icon(Icons.search, size: 20, color: r.muted),
        suffixIcon: f.query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () {
                  _search.clear();
                  f.query = '';
                  _changed();
                },
              ),
        filled: true,
        fillColor: r.field,
        contentPadding: EdgeInsets.zero,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    ),
  );

  Future<void> _openSearch() async {
    final pick = await openSearch(
      context,
      brand: widget.brand,
      initial: f.query,
    );
    if (pick == null || !mounted) return;
    if (pick.brandId != null) {
      final b = Store.i.brandById[pick.brandId];
      if (b != null) {
        openBrand(b);
      }
      return;
    }
    if (pick.apply != null) {
      // a category: becomes a filter, and the text search is cleared
      pick.apply!(f);
      f.query = '';
      _search.clear();
      if (_home) Prefs.setGender(f.gender);
    } else if (pick.query != null) {
      f.query = pick.query!;
      _search.text = pick.query!;
    }
    _changed();
  }

  Widget _filterButton(RC r, Store s) {
    final n = f.count;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Badge(
        isLabelVisible: n > 0,
        label: Text('$n'),
        backgroundColor: r.pink,
        offset: const Offset(-2, 2),
        child: IconButton.outlined(
          tooltip: 'Filters',
          style: IconButton.styleFrom(
            side: BorderSide(color: n > 0 ? r.ink : r.line, width: 1.4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            fixedSize: const Size(44, 44),
          ),
          onPressed: s.deals.isEmpty ? null : _openFilters,
          icon: Icon(Icons.tune, size: 20, color: r.ink),
        ),
      ),
    );
  }

  /// One chip that shows who you're shopping for; tap it to switch.
  Widget _genderChip(RC r) {
    final picked = f.gender != 'All';
    final label = whoLabel(f.gender);
    return PopupMenuButton<String>(
      tooltip: 'Shopping for',
      color: r.card,
      surfaceTintColor: Colors.transparent,
      position: PopupMenuPosition.under,
      initialValue: f.gender,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (g) {
        f.gender = g;
        if (g == 'Women' || g == 'Men') f.ages = {}; // kids' ages only
        if (_home) Prefs.setGender(g);
        _changed();
      },
      itemBuilder: (_) => [
        for (final g in whoOptions)
          PopupMenuItem(
            value: g,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    g == 'All' ? 'Everyone' : g,
                    style: TextStyle(
                      fontWeight: f.gender == g
                          ? FontWeight.w800
                          : FontWeight.w500,
                      color: f.gender == g ? r.pink : r.ink,
                    ),
                  ),
                ),
                if (f.gender == g) Icon(Icons.check, size: 18, color: r.pink),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.only(left: 13, right: 8),
        decoration: ShapeDecoration(
          color: picked ? r.chipOn : r.field,
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: picked ? r.chipOnText : r.ink,
              ),
            ),
            Icon(
              Icons.arrow_drop_down,
              size: 20,
              color: picked ? r.chipOnText : r.ink,
            ),
          ],
        ),
      ),
    );
  }

  /// Who-you're-shopping-for chip, then quick picks, in one scrollable row.
  Widget _chipsRow(RC r) {
    Widget pill(
      String label,
      bool on,
      VoidCallback tap, {
      bool gender = false,
    }) {
      final bg = on
          ? (gender ? r.chipOn : r.pink)
          : (gender ? r.field : r.soft);
      final fg = on
          ? (gender ? r.chipOnText : Colors.white)
          : (gender ? r.ink : r.pink);
      return Material(
        color: bg,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: fg,
                ),
              ),
            ),
          ),
        ),
      );
    }

    final items = <Widget>[
      _genderChip(r),
      Container(
        width: 1,
        margin: const EdgeInsets.symmetric(vertical: 8),
        color: r.line,
      ),
      for (final t in _tiles)
        pill(t.label, t.isOn(f), () {
          t.set(f, !t.isOn(f));
          if (t.isOn(f)) Track.event('chip', {'name': t.label});
          _changed();
        }),
    ];
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 7),
        itemBuilder: (_, i) => items[i],
      ),
    );
  }

  /// "Your 10 picks for today": opens the swipe deck.
  Widget _picksCard(RC r) {
    final deck = _deck ??= Taste.dailyDeck(Store.i.deals, f.gender);
    if (deck.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
      child: Material(
        color: r.soft,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => openTodaysPicks(context, deck),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Row(
              children: [
                SizedBox(
                  width: 78,
                  height: 64,
                  child: Stack(
                    children: [
                      for (var k = min(2, deck.length - 1); k >= 0; k--)
                        Positioned(
                          left: k * 16.0,
                          top: k * 3.0,
                          child: Transform.rotate(
                            angle: (k - 1) * .12,
                            child: Container(
                              width: 44,
                              height: 58,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(color: r.bg, width: 2),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: DealImage(deck[k].image, cacheWidth: 150),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Your ${deck.length} picks for today',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: r.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        Taste.ready
                            ? 'Swipe right on what you like'
                            : 'Swipe a few, and Home learns your style',
                        style: TextStyle(color: r.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: r.pink,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Text(
                    'Swipe',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Items that went on sale in the last few hours, with how long ago.
  Widget _justDropped(RC r, List<Deal> items) {
    String when(int m) => m < 1
        ? 'Just now'
        : m < 60
        ? '$m min ago'
        : '${m ~/ 60} h ago';
    // a very light grey panel while open, so the row reads as one block
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(top: 10),
      padding: EdgeInsets.only(
        top: _droppedOpen ? 10 : 0,
        bottom: _droppedOpen ? 14 : 0,
      ),
      color: _droppedOpen
          ? (r.dark ? Rang.dCard : const Color(0xFFF6F5F8))
          : Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _droppedOpen = !_droppedOpen),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 6),
              child: Row(
                children: [
                  const _LiveDot(),
                  const SizedBox(width: 8),
                  Text(
                    'Just dropped',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: r.ink,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${plain(items.length)} new',
                    style: TextStyle(color: r.muted, fontSize: 13),
                  ),
                  const Spacer(),
                  if (_droppedOpen)
                    TextButton(
                      onPressed: () {
                        f.sort = SortBy.newest;
                        _changed();
                      },
                      child: Text(
                        'See all',
                        style: TextStyle(
                          color: r.pink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  else
                    const SizedBox(height: 48),
                  AnimatedRotation(
                    turns: _droppedOpen ? .5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: r.ink,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
          if (_droppedOpen)
            SizedBox(
              height: 232,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: items.length.clamp(0, 20),
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (c, i) {
                  final d = items[i];
                  return GestureDetector(
                    onTap: () => showProduct(c, d),
                    child: SizedBox(
                      width: 124,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  DealImage(d.image, cacheWidth: 300),
                                  Positioned(
                                    left: 6,
                                    top: 6,
                                    child: OffBadge(d.off),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            when(d.minutesAgo ?? 0),
                            style: TextStyle(
                              color: r.pink,
                              fontWeight: FontWeight.w800,
                              fontSize: 11.5,
                            ),
                          ),
                          Text(
                            Store.i.brandName(d.brand),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: r.muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            rupees(d.price),
                            style: TextStyle(
                              color: r.ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  /// Small brand bubbles with the top discount as a badge; scrolls away.
  Widget _brandStrip(RC r, List<Brand> live) => SizedBox(
    height: 82,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      itemCount: live.length + 1,
      separatorBuilder: (_, _) => const SizedBox(width: 10),
      itemBuilder: (c, i) {
        if (i == live.length) {
          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: widget.onAlerts,
            child: SizedBox(
              width: 54,
              child: Column(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: r.field,
                    ),
                    child: Icon(Icons.arrow_forward, color: r.ink, size: 20),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'All ${live.length}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: r.ink,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        final b = live[i];
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => openBrand(b),
          child: SizedBox(
            width: 54,
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.bottomCenter,
                  children: [
                    Monogram(b.id, b.name, size: 40, ring: true),
                    Positioned(
                      bottom: -6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: r.pink,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: r.bg, width: 1.5),
                        ),
                        child: Text(
                          '${b.maxOff}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  b.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: r.ink,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _resultsHead(RC r, int n) {
    final title = f.query.isNotEmpty || f.count > 0
        ? '${plain(n)} deals'
        : _home && f.sort == SortBy.forYou
        ? 'Picked for you'
        : _home && f.gender == 'All'
        ? 'Biggest drops'
        : '${plain(n)} deals';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
      child: Row(
        children: [
          Flexible(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: r.ink,
              ),
            ),
          ),
          if (f.count > 0)
            TextButton(
              onPressed: () {
                f.clearSheet();
                _changed();
              },
              child: Text(
                'Clear filters',
                style: TextStyle(color: r.pink, fontWeight: FontWeight.w700),
              ),
            ),
          const Spacer(),
          PopupMenuButton<SortBy>(
            tooltip: 'Sort',
            initialValue: f.sort,
            onSelected: (v) {
              f.sort = v;
              _changed();
            },
            itemBuilder: (_) => [
              for (final e in sortLabels.entries)
                CheckedPopupMenuItem(
                  value: e.key,
                  checked: f.sort == e.key,
                  child: Text(e.value),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.swap_vert, size: 18, color: r.muted),
                  const SizedBox(width: 4),
                  Text(
                    _shortSort[f.sort]!,
                    style: TextStyle(
                      color: r.ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyView(RC r) => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.search_off, size: 44, color: r.muted),
        const SizedBox(height: 12),
        Text(
          'No deals match',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 16,
            color: r.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Try fewer filters or a different search.',
          textAlign: TextAlign.center,
          style: TextStyle(color: r.muted),
        ),
        const SizedBox(height: 14),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: r.pink),
          onPressed: () {
            _search.clear();
            f
              ..query = ''
              ..clearSheet();
            _changed();
          },
          child: const Text('Clear search and filters'),
        ),
      ],
    ),
  );
}

Widget _errorView(RC r, Store s) => Padding(
  padding: const EdgeInsets.all(32),
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        s.serverError ? Icons.cloud_off : Icons.wifi_off,
        size: 44,
        color: r.muted,
      ),
      const SizedBox(height: 12),
      Text(
        s.serverError
            ? 'Deals are being updated. Please try again in a few minutes.'
            : "Couldn't load deals. Check your internet connection.",
        textAlign: TextAlign.center,
        style: TextStyle(color: r.ink, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 14),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: r.pink),
        onPressed: s.load,
        child: const Text('Try again'),
      ),
    ],
  ),
);

// ---------------------------------------------------------------- brands

class BrandsScreen extends StatefulWidget {
  const BrandsScreen({super.key});
  @override
  State<BrandsScreen> createState() => _BrandsScreenState();
}

class _BrandsScreenState extends State<BrandsScreen> {
  String q = '';

  @override
  void initState() {
    super.initState();
    Store.i.addListener(_on);
  }

  @override
  void dispose() {
    Store.i.removeListener(_on);
    super.dispose();
  }

  void _on() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    final s = Store.i;
    final favs = Prefs.favBrands;
    final match = s.brands
        .where((b) => b.name.toLowerCase().contains(q.toLowerCase()))
        .toList();
    final on = match.where((b) => b.hasSale).toList();
    final off = match.where((b) => !b.hasSale).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final top = on.isEmpty ? 1 : on.first.onSale;

    Widget row(Brand b) {
      final fav = favs.contains(b.id);
      return InkWell(
        // no sale: the brand's own website, so the row still goes somewhere
        onTap: () => b.hasSale ? openBrand(b) : openBrandSite(b),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          child: Row(
            children: [
              Monogram(b.id, b.name, size: 42, grey: !b.hasSale),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: r.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (b.hasSale) ...[
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: b.saleText,
                              style: TextStyle(
                                color: r.green,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextSpan(
                              text: b.manual
                                  ? ' · up to ${b.maxOff}% off on their website'
                                  : ' · up to ${b.maxOff}% off',
                            ),
                          ],
                        ),
                        style: TextStyle(fontSize: 12.5, color: r.muted),
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: b.manual ? .15 : b.onSale / top,
                          minHeight: 4,
                          backgroundColor: r.line,
                          color: r.pink,
                        ),
                      ),
                    ] else
                      Text(
                        fav
                            ? "We'll tell you when the sale starts"
                            : 'No sale right now',
                        style: TextStyle(fontSize: 12.5, color: r.muted),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch(
                    value: fav,
                    activeThumbColor: Colors.white,
                    activeTrackColor: r.pink,
                    onChanged: (_) async {
                      if (!fav) await Alerts.askPermission();
                      await Prefs.toggleFavBrand(b.id);
                      setState(() {});
                    },
                  ),
                  Text(
                    'Alert',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: r.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: Centered(
        child: RefreshIndicator(
          color: r.pink,
          onRefresh: s.load,
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                backgroundColor: r.bg,
                surfaceTintColor: Colors.transparent,
                title: Text(
                  'Brands',
                  style: TextStyle(fontWeight: FontWeight.w800, color: r.ink),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        onChanged: (v) => setState(() => q = v),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Search ${s.brands.length} brands',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          filled: true,
                          fillColor: r.field,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Turn on Alert to get a notification when a brand starts a sale or cuts prices further.',
                        style: TextStyle(color: r.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ),
              if (s.brands.isEmpty && s.error != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _errorView(r, s),
                )
              else if (s.brands.isEmpty)
                const BrandListSkeleton()
              else ...[
                if (on.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _groupHead(r, 'Sale on · ${on.length}'),
                  ),
                SliverList.builder(
                  itemCount: on.length,
                  itemBuilder: (c, i) => row(on[i]),
                ),
                if (off.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _groupHead(r, 'No sale right now · ${off.length}'),
                  ),
                SliverList.builder(
                  itemCount: off.length,
                  itemBuilder: (c, i) => row(off[i]),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Widget _groupHead(RC r, String t) => Padding(
  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
  child: Text(
    t.toUpperCase(),
    style: TextStyle(
      color: r.muted,
      fontWeight: FontWeight.w800,
      fontSize: 11.5,
      letterSpacing: .8,
    ),
  ),
);

// ---------------------------------------------------------------- saved

class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});
  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  @override
  void initState() {
    super.initState();
    Store.i.addListener(_on);
  }

  @override
  void dispose() {
    Store.i.removeListener(_on);
    super.dispose();
  }

  void _on() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    final s = Store.i;
    final saved = Prefs.saved;
    final w = MediaQuery.sizeOf(context).width.clamp(0.0, maxContentWidth);
    return Scaffold(
      body: Centered(
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              backgroundColor: r.bg,
              surfaceTintColor: Colors.transparent,
              title: Text(
                'Saved',
                style: TextStyle(fontWeight: FontWeight.w800, color: r.ink),
              ),
            ),
            if (saved.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.favorite_border, size: 44, color: r.pink),
                      const SizedBox(height: 12),
                      Text(
                        'Nothing saved yet',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: r.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tap ♡ on any deal to keep it here. We show you if its price drops or the sale ends.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: r.muted),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: w > 1100
                        ? 5
                        : w > 840
                        ? 4
                        : w > 600
                        ? 3
                        : 2,
                    mainAxisSpacing: 18,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.5,
                  ),
                  delegate: SliverChildBuilderDelegate((c, i) {
                    final old = saved[i];
                    final now = s.dealById[old.id];
                    String? status;
                    if (s.deals.isNotEmpty && now == null) {
                      status = 'SALE ENDED';
                    } else if (now != null && now.price < old.price) {
                      status = 'PRICE DROPPED';
                    }
                    return DealCard(
                      deal: now ?? old,
                      status: status,
                      onSavedChanged: () => setState(() {}),
                    );
                  }, childCount: saved.length),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- profile / settings

class ProfileScreen extends StatefulWidget {
  final ValueNotifier<String> theme;
  const ProfileScreen({super.key, required this.theme});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    Account.i.addListener(_on);
  }

  @override
  void dispose() {
    Account.i.removeListener(_on);
    super.dispose();
  }

  void _on() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    final s = Store.i;
    Widget group(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Text(
              title.toUpperCase(),
              style: TextStyle(
                color: r.muted,
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
                letterSpacing: .8,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: r.card,
              border: Border.all(color: r.line),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(children: children),
          ),
        ],
      ),
    );

    Widget tile(
      IconData icon,
      String title, {
      String? subtitle,
      VoidCallback? onTap,
      IconData? trailing = Icons.chevron_right,
    }) => ListTile(
      leading: Icon(icon, color: r.ink),
      title: Text(
        title,
        style: TextStyle(fontWeight: FontWeight.w600, color: r.ink),
      ),
      subtitle: subtitle == null
          ? null
          : Text(subtitle, style: TextStyle(color: r.muted, fontSize: 12.5)),
      trailing: trailing == null
          ? null
          : Icon(trailing, size: 18, color: r.muted),
      onTap: onTap,
    );
    Widget line() => Divider(height: 1, color: r.line);
    void toast(String m) =>
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    const shopFor = {
      'All': 'Everyone',
      'Women': 'Women',
      'Men': 'Men',
      'Boys': 'Boys',
      'Girls': 'Girls',
      'Kids': 'Kids',
    };
    final favCount = Prefs.favBrands.length;

    return Scaffold(
      body: Centered(
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              backgroundColor: r.bg,
              surfaceTintColor: Colors.transparent,
              title: Text(
                'Profile',
                style: TextStyle(fontWeight: FontWeight.w800, color: r.ink),
              ),
            ),
            if (Account.i.enabled)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: AccountCard(),
                ),
              ),
            SliverToBoxAdapter(
              child: group('Your preferences', [
                tile(
                  Icons.tune_rounded,
                  'Edit preferences',
                  subtitle:
                      'Shopping for ${shopFor[Prefs.gender] ?? 'Everyone'} · '
                      '$favCount ${favCount == 1 ? 'brand' : 'brands'} followed',
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        fullscreenDialog: true,
                        builder: (_) => const Onboarding(),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
                ),
              ]),
            ),
            SliverToBoxAdapter(
              child: group('Appearance', [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Row(
                    children: [
                      Icon(Icons.contrast, color: r.ink),
                      const SizedBox(width: 12),
                      Text(
                        'Theme',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: r.ink,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: r.chipOn,
                        selectedForegroundColor: r.chipOnText,
                        foregroundColor: r.ink,
                        side: BorderSide(color: r.line),
                      ),
                      segments: const [
                        ButtonSegment(
                          value: 'system',
                          icon: Icon(Icons.brightness_auto_outlined),
                          label: Text('System'),
                        ),
                        ButtonSegment(
                          value: 'light',
                          icon: Icon(Icons.light_mode_outlined),
                          label: Text('Light'),
                        ),
                        ButtonSegment(
                          value: 'dark',
                          icon: Icon(Icons.dark_mode_outlined),
                          label: Text('Dark'),
                        ),
                      ],
                      selected: {widget.theme.value},
                      onSelectionChanged: (v) async {
                        widget.theme.value = v.first;
                        await Prefs.setTheme(v.first);
                        setState(() {});
                      },
                    ),
                  ),
                ),
              ]),
            ),
            SliverToBoxAdapter(
              child: group('Notifications', [
                SwitchListTile(
                  value: Prefs.alertsOn,
                  activeThumbColor: Colors.white,
                  activeTrackColor: r.pink,
                  secondary: Icon(
                    Icons.notifications_active_outlined,
                    color: r.ink,
                  ),
                  title: Text(
                    'Sale alerts',
                    style: TextStyle(fontWeight: FontWeight.w700, color: r.ink),
                  ),
                  subtitle: Text(
                    Prefs.favBrands.isEmpty
                        ? 'Turn on Alert for brands in the Brands tab'
                        : '${Prefs.favBrands.length} brands with alerts on',
                    style: TextStyle(color: r.muted, fontSize: 12.5),
                  ),
                  onChanged: (v) async {
                    if (v) await Alerts.askPermission();
                    await Prefs.setAlertsOn(v);
                    setState(() {});
                  },
                ),
                if (!kIsWeb) ...[
                  line(),
                  SwitchListTile(
                    value: Prefs.savedAlertsOn,
                    activeThumbColor: Colors.white,
                    activeTrackColor: r.pink,
                    secondary: Icon(Icons.favorite_border, color: r.ink),
                    title: Text(
                      'Saved item alerts',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: r.ink,
                      ),
                    ),
                    subtitle: Text(
                      'Price dropped, back in stock, or one size left',
                      style: TextStyle(color: r.muted, fontSize: 12.5),
                    ),
                    onChanged: (v) async {
                      if (v) await Alerts.askPermission();
                      await Prefs.setSavedAlertsOn(v);
                      setState(() {});
                    },
                  ),
                ],
              ]),
            ),
            SliverToBoxAdapter(
              child: group('Help', [
                tile(
                  Icons.rate_review_outlined,
                  'Send feedback',
                  subtitle: 'Tell us what you like or what\'s missing',
                  onTap: () => showFeedback(context),
                ),
                line(),
                tile(
                  Icons.mail_outline,
                  'Contact us',
                  subtitle: contactEmail,
                  trailing: Icons.open_in_new,
                  onTap: () => launchUrl(
                    Uri(
                      scheme: 'mailto',
                      path: contactEmail,
                      query: 'subject=${Uri.encodeComponent('Sale Mela')}',
                    ),
                  ),
                ),
                line(),
                tile(
                  Icons.ios_share_rounded,
                  'Share Sale Mela',
                  subtitle: 'Send the app to friends and family',
                  onTap: () => SharePlus.instance.share(
                    ShareParams(
                      text:
                          'Every sale from Pakistani clothing brands in one app: '
                          'https://masabomair.github.io/pkdeals/',
                    ),
                  ),
                ),
              ]),
            ),
            SliverToBoxAdapter(
              child: group('Data on this ${kIsWeb ? 'browser' : 'phone'}', [
                tile(
                  Icons.history,
                  'Clear recent searches',
                  trailing: null,
                  onTap: () async {
                    await Prefs.clearRecentSearches();
                    toast('Recent searches cleared.');
                  },
                ),
                if (!Account.i.signedIn) ...[
                  line(),
                  tile(
                    Icons.delete_outline,
                    'Clear saved items and alerts',
                    subtitle:
                        'Removes saved items, followed brands and notifications from this ${kIsWeb ? 'browser' : 'phone'}',
                    trailing: null,
                    onTap: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('Clear everything?'),
                          content: Text(
                            'Your ${Prefs.saved.length} saved items and $favCount followed brands '
                            'will be removed. This can\'t be undone.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: r.pink,
                              ),
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('Clear'),
                            ),
                          ],
                        ),
                      );
                      if (ok != true) return;
                      await Prefs.resetGuestData();
                      await Inbox.clear();
                      await Taste.clear();
                      if (!mounted) return;
                      setState(() {});
                      toast('Cleared. Saved items and alerts are gone.');
                    },
                  ),
                ],
              ]),
            ),
            SliverToBoxAdapter(
              child: group('About', [
                ListTile(
                  leading: Icon(Icons.update, color: r.ink),
                  title: Text(
                    'Deals updated',
                    style: TextStyle(fontWeight: FontWeight.w600, color: r.ink),
                  ),
                  subtitle: Text(
                    s.updated == null
                        ? 'Not loaded yet'
                        : '${ago(s.updated)} · ${plain(s.deals.length)} deals from ${s.brands.length} brands',
                    style: TextStyle(color: r.muted, fontSize: 12.5),
                  ),
                ),
                Divider(height: 1, color: r.line),
                ListTile(
                  leading: Icon(Icons.public, color: r.ink),
                  title: Text(
                    'Sale Mela website',
                    style: TextStyle(fontWeight: FontWeight.w600, color: r.ink),
                  ),
                  subtitle: Text(
                    'Use it on a laptop or share the APK',
                    style: TextStyle(color: r.muted, fontSize: 12.5),
                  ),
                  trailing: Icon(Icons.open_in_new, size: 18, color: r.muted),
                  onTap: () => launchUrl(
                    Uri.parse('https://masabomair.github.io/pkdeals/'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
                Divider(height: 1, color: r.line),
                ListTile(
                  leading: Icon(Icons.privacy_tip_outlined, color: r.ink),
                  title: Text(
                    'Privacy policy',
                    style: TextStyle(fontWeight: FontWeight.w600, color: r.ink),
                  ),
                  trailing: Icon(Icons.open_in_new, size: 18, color: r.muted),
                  onTap: () => launchUrl(
                    Uri.parse(
                      'https://masabomair.github.io/pkdeals/privacy.html',
                    ),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
                line(),
                FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder: (_, snap) => tile(
                    Icons.info_outline,
                    'Version',
                    subtitle: snap.data == null
                        ? '…'
                        : '${snap.data!.version} (${snap.data!.buildNumber})',
                    trailing: null,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: Text(
                    'Sale Mela is independent and not affiliated with any brand shown. Brand names, '
                    'logos and product photos belong to their owners; prices and stock come from '
                    "each brand's public website.",
                    style: TextStyle(color: r.muted, fontSize: 12, height: 1.4),
                  ),
                ),
              ]),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }
}

/// A softly pulsing pink dot meaning "live".
class _LiveDot extends StatefulWidget {
  const _LiveDot();
  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: .35, end: 1.0).animate(_c),
    child: Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: RC.of(context).pink,
        shape: BoxShape.circle,
      ),
    ),
  );
}
