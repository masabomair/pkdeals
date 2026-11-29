import 'analytics.dart';

import 'package:material_ui/material_ui.dart';

import 'assistant.dart';
import 'data.dart';
import 'open.dart' show openBrand;
import 'taste.dart';
import 'ui.dart';

/// One message in the chat.
class _Msg {
  final bool mine;
  final String text;
  final List<String> labels;
  final List<Deal> deals;
  final int total;
  final Filters? filters; // "See all" opens these
  final List<Brand> brands; // brand status cards
  _Msg.me(this.text)
    : mine = true,
      labels = const [],
      deals = const [],
      total = 0,
      filters = null,
      brands = const [];
  _Msg.bot(
    this.text, {
    this.labels = const [],
    this.deals = const [],
    this.total = 0,
    this.filters,
    this.brands = const [],
  }) : mine = false;
}

const _examples = [
  'Lawn 3 piece under 3000',
  "Men's black kurta",
  'Eid dress for my daughter',
  'Winter khaddar unstitched',
  'Biggest discounts today',
  'Is Khaadi on sale?',
];

/// Works out the assistant's answer to one message.
_Msg _answer(String text) {
  final s = Store.i;
  if (s.deals.isEmpty) {
    return _Msg.bot('Deals are still loading. Try again in a moment.');
  }
  final u = understand(text, s.brands);
  Track.event('ask', {'intent': u.intent.name, 'understood': u.labels.length});
  switch (u.intent) {
    case AskIntent.greet:
      return _Msg.bot(
        'Assalam o alaikum! Tell me what you\'re looking for and I\'ll find the deals. '
        'For example: "lawn 3 piece under 3000" or "bachon ke kurte".',
      );
    case AskIntent.thanks:
      return _Msg.bot('You\'re welcome! Happy shopping.');
    case AskIntent.help:
      return _Msg.bot(
        'I search every sale on Sale Mela for you. Tell me who it\'s for (women, men, kids), '
        'what (kurta, suit, jeans…), the fabric (lawn, khaddar…), a colour, a budget '
        '("under 3000") or a brand. Roman Urdu works too: "kala kurta 2k se kam".',
      );
    case AskIntent.brandStatus:
      return _brandStatus(u.brands);
    case AskIntent.search:
      return _search(u);
  }
}

_Msg _brandStatus(List<Brand> brands) {
  final lines = <String>[];
  for (final b in brands) {
    if (b.manual) {
      lines.add(
        b.saleLive
            ? '${b.name}\'s sale is live: up to ${b.maxOff}% off on their website.'
            : 'No sale at ${b.name} right now. Turn on alerts and I\'ll tell you when it starts.',
      );
    } else if (b.hasSale) {
      lines.add(
        '${b.name} has ${plain(b.onSale)} items on sale, up to ${b.maxOff}% off.',
      );
    } else {
      lines.add(
        'No sale at ${b.name} right now. Turn on alerts and I\'ll tell you when it starts.',
      );
    }
  }
  final withItems = brands.where((b) => !b.manual && b.hasSale).toList();
  if (withItems.length == 1) {
    final f = Filters()
      ..brands = {withItems.first.id}
      ..sort = SortBy.off;
    final list = f.apply(Store.i.deals);
    return _Msg.bot(
      lines.join('\n'),
      deals: list.take(10).toList(),
      total: list.length,
      filters: f,
      brands: brands,
    );
  }
  return _Msg.bot(lines.join('\n'), brands: brands);
}

_Msg _search(Understood u) {
  final f = u.filters;
  if (f.sort == SortBy.off && Taste.ready) f.sort = SortBy.forYou;
  final all = Store.i.deals;

  // brands whose sites can't be read have no items: say so
  final manual = Store.i.brands
      .where((b) => f.brands.contains(b.id) && b.manual)
      .toList();
  if (manual.isNotEmpty && manual.length == f.brands.length) {
    return _brandStatus(manual);
  }

  if (u.labels.isEmpty && u.extra.isEmpty) {
    return _Msg.bot(
      'I didn\'t quite get that. Try something like "women lawn under 3000", '
      '"men kurta" or "kids jackets".',
    );
  }

  var note = '';
  var list = <Deal>[];
  if (u.extra.isNotEmpty) {
    f.query = u.extra.join(' ');
    list = f.apply(all);
    if (list.isEmpty) {
      if (u.labels.isEmpty) {
        // nothing else understood: don't show every deal, say so
        return _Msg.bot(
          'Sorry, I didn\'t understand "${f.query}". Try telling me who it\'s for and what, '
          'like "bachon ke kurte", "women lawn 3 piece" or "men black kurta under 3000".',
        );
      }
      note = 'I couldn\'t find "${f.query}", so I left it out. ';
      f.query = '';
    }
  }
  if (list.isEmpty) list = f.apply(all);

  // nothing at all: loosen one thing at a time, most specific first
  if (list.isEmpty) {
    final steps = <(String, void Function())>[
      ('the price limit', () => f.priceMin = f.priceMax = null),
      ('the colour', () => f.colors = {}),
      ('the fabric', () => f.fabrics = {}),
      ('the number of pieces', () => f.pieces = {}),
      ('the minimum discount', () => f.minOff = 0),
      ('"new today"', () => f.newOnly = false),
      ('"last chance"', () => f.lastChance = false),
      ('the kind of item', () => f.kinds = {}),
    ];
    for (final (what, loosen) in steps) {
      loosen();
      list = f.apply(all);
      if (list.isNotEmpty) {
        note += 'No exact matches, so I left out $what. ';
        break;
      }
    }
  }
  if (list.isEmpty) {
    return _Msg.bot(
      '${note}Nothing on sale matches that right now. Try a wider budget, or turn on alerts for a brand.',
    );
  }

  final order = switch (f.sort) {
    SortBy.low => 'cheapest first',
    SortBy.forYou => 'picked for your taste',
    SortBy.newest => 'newest first',
    _ => 'biggest discounts first',
  };
  final n = list.length;
  return _Msg.bot(
    '$note${n == 1 ? 'Found 1 deal' : 'Found ${plain(n)} deals'}, $order.',
    labels: u.labels,
    deals: list.take(10).toList(),
    total: n,
    filters: f,
  );
}

/// The chat screen: "Ask Sale Mela".
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _msgs = <_Msg>[
    _Msg.bot(
      'Hi! I\'m the Sale Mela assistant. Tell me what you\'re shopping for and I\'ll find it '
      'in today\'s sales. English or Roman Urdu, both are fine.',
    ),
  ];
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final t = (text ?? _input.text).trim();
    if (t.isEmpty) return;
    _input.clear();
    setState(() {
      _msgs.add(_Msg.me(t));
      _msgs.add(_answer(t));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    return Scaffold(
      backgroundColor: r.bg,
      appBar: AppBar(
        backgroundColor: r.bg,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: r.soft,
              child: Icon(Icons.auto_awesome, size: 18, color: r.pink),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ask Sale Mela',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: r.ink,
                  ),
                ),
                Text(
                  'Searches every sale for you',
                  style: TextStyle(fontSize: 11.5, color: r.muted),
                ),
              ],
            ),
          ],
        ),
      ),
      body: Centered(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                itemCount: _msgs.length + (_msgs.length == 1 ? 1 : 0),
                itemBuilder: (c, i) {
                  if (i == _msgs.length) return _examplesView(r);
                  return _bubble(c, r, _msgs[i]);
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                decoration: BoxDecoration(
                  color: r.bg,
                  border: Border(top: BorderSide(color: r.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        minLines: 1,
                        maxLines: 3,
                        decoration: InputDecoration(
                          hintText: 'e.g. lawn suit under 3000',
                          filled: true,
                          fillColor: r.field,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: r.pink,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: _send,
                      icon: const Icon(Icons.send_rounded),
                      tooltip: 'Send',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _examplesView(RC r) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in _examples)
          ActionChip(
            label: Text(e),
            labelStyle: TextStyle(
              color: r.pink,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            backgroundColor: r.soft,
            side: BorderSide.none,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(99),
            ),
            onPressed: () => _send(e),
          ),
      ],
    ),
  );

  Widget _bubble(BuildContext c, RC r, _Msg m) {
    final maxW = MediaQuery.sizeOf(c).width * .8;
    if (m.mine) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(maxWidth: maxW),
          margin: const EdgeInsets.only(top: 10, left: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: r.pink,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(
            m.text,
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            constraints: BoxConstraints(maxWidth: maxW),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: r.field,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(18),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.text,
                  style: TextStyle(color: r.ink, fontSize: 15, height: 1.35),
                ),
                if (m.labels.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final l in m.labels)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: r.bg,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            l,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: r.pink,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (m.deals.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 218,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: m.deals.length + (m.total > m.deals.length ? 1 : 0),
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (c, i) => i == m.deals.length
                    ? _seeAll(c, r, m)
                    : _card(c, r, m.deals[i]),
              ),
            ),
          ],
          for (final b in m.brands) _brandButton(c, r, b),
        ],
      ),
    );
  }

  Widget _card(BuildContext c, RC r, Deal d) => GestureDetector(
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
                  Positioned(left: 6, top: 6, child: OffBadge(d.off)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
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

  Widget _seeAll(BuildContext c, RC r, _Msg m) => GestureDetector(
    onTap: () => Navigator.of(c).push(
      MaterialPageRoute(
        builder: (_) => ResultsScreen(filters: m.filters!, title: m.text),
      ),
    ),
    child: Container(
      width: 110,
      margin: const EdgeInsets.only(bottom: 40),
      decoration: BoxDecoration(
        color: r.soft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.arrow_forward_rounded, color: r.pink),
          const SizedBox(height: 6),
          Text(
            'See all\n${plain(m.total)}',
            textAlign: TextAlign.center,
            style: TextStyle(color: r.pink, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    ),
  );

  Widget _brandButton(BuildContext c, RC r, Brand b) {
    final following = Prefs.favBrands.contains(b.id);
    final open = b.hasSale;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        children: [
          if (open)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: r.pink),
              onPressed: () => openBrand(b),
              icon: Icon(
                b.manual ? Icons.open_in_new : Icons.storefront,
                size: 18,
              ),
              label: Text(b.manual ? 'Shop on ${b.name}' : 'See ${b.name}'),
            ),
          OutlinedButton.icon(
            onPressed: following
                ? null
                : () async {
                    await Prefs.toggleFavBrand(b.id);
                    if (mounted) setState(() {});
                  },
            icon: Icon(
              following ? Icons.notifications_active : Icons.notifications_none,
              size: 18,
            ),
            label: Text(following ? 'Alerts on' : 'Alert me about ${b.name}'),
          ),
        ],
      ),
    );
  }
}

/// All deals for a request, from the assistant's "See all".
class ResultsScreen extends StatefulWidget {
  final Filters filters;
  final String title;
  const ResultsScreen({super.key, required this.filters, required this.title});
  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  int _limit = 60;
  late final List<Deal> _list = widget.filters.apply(Store.i.deals);

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    return Scaffold(
      backgroundColor: r.bg,
      appBar: AppBar(
        backgroundColor: r.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(
          '${plain(_list.length)} deals',
          style: TextStyle(fontWeight: FontWeight.w800, color: r.ink),
        ),
      ),
      body: Centered(
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 1200 && _limit < _list.length) {
              setState(() => _limit += 60);
            }
            return false;
          },
          child: CustomScrollView(
            slivers: [DealGrid(deals: _list, limit: _limit)],
          ),
        ),
      ),
    );
  }
}
