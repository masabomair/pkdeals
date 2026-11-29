import 'analytics.dart';

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'onboarding.dart' show setupRevision;
import 'taste.dart';
import 'ui.dart';

/// Tinder-style deck: swipe right to like, left for "not for me", heart to
/// save. Every swipe teaches [Taste], which orders Home "For you".
class SwipeDeck extends StatefulWidget {
  final List<Deal> deals;

  /// Called after the last card (with how many were liked or saved).
  final void Function(int liked) onFinished;
  const SwipeDeck({super.key, required this.deals, required this.onFinished});
  @override
  State<SwipeDeck> createState() => _SwipeDeckState();
}

class _SwipeDeckState extends State<SwipeDeck>
    with SingleTickerProviderStateMixin {
  int _i = 0, _liked = 0;
  Offset _drag = Offset.zero;
  late final _fly = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  Animation<Offset>? _flyAnim;

  @override
  void dispose() {
    _fly.dispose();
    super.dispose();
  }

  Future<void> _decide(int dir, {bool save = false}) async {
    if (_i >= widget.deals.length || _fly.isAnimating) return;
    final d = widget.deals[_i];
    final w = MediaQuery.sizeOf(context).width;
    // fly the card off screen (up for save)
    _flyAnim = Tween<Offset>(
      begin: _drag,
      end: save ? Offset(0, -w * 1.6) : Offset(dir * w * 1.4, _drag.dy + 40),
    ).animate(CurvedAnimation(parent: _fly, curve: Curves.easeIn));
    _fly.addListener(_tick);
    await _fly.forward(from: 0);
    _fly.removeListener(_tick);
    if (save) {
      // saving teaches Taste too (Prefs.toggleSaved)
      if (!Prefs.isSaved(d.id)) {
        await Prefs.toggleSaved(d);
      } else {
        await Taste.saved(d);
      }
      _liked++;
    } else if (dir > 0) {
      await Taste.like(d);
      _liked++;
    } else {
      await Taste.nope(d);
    }
    await Taste.markSwiped(d);
    Track.event('swipe', {
      'action': save ? 'save' : (dir > 0 ? 'like' : 'nope'),
    });
    if (!mounted) return;
    setState(() {
      _i++;
      _drag = Offset.zero;
    });
    if (_i >= widget.deals.length) widget.onFinished(_liked);
  }

  void _tick() => setState(() => _drag = _flyAnim!.value);

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    final deals = widget.deals;
    if (deals.isEmpty) {
      return Center(
        child: Shimmer(
          child: Container(
            margin: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: r.field,
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
      );
    }
    final left = deals.length - _i;
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // the next two cards peek out underneath
                for (var k = min(2, left - 1); k >= 1; k--)
                  Transform.translate(
                    offset: Offset(0, 14.0 * k),
                    child: Transform.scale(
                      scale: 1 - .05 * k,
                      child: _card(r, deals[_i + k], interactive: false),
                    ),
                  ),
                if (left > 0) _top(r, deals[_i]),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _round(
                r,
                Icons.close_rounded,
                r.muted,
                56,
                'Not for me',
                () => _decide(-1),
              ),
              const SizedBox(width: 18),
              _round(
                r,
                Icons.favorite_rounded,
                r.pink,
                48,
                'Save',
                () => _decide(0, save: true),
              ),
              const SizedBox(width: 18),
              _round(
                r,
                Icons.check_rounded,
                r.green,
                56,
                'Like',
                () => _decide(1),
              ),
            ],
          ),
        ),
        Text(
          left > 0 ? '${_i + 1} of ${deals.length}' : '',
          style: TextStyle(color: r.muted, fontSize: 12.5),
        ),
      ],
    );
  }

  Widget _round(
    RC r,
    IconData icon,
    Color c,
    double size,
    String tip,
    VoidCallback onTap,
  ) => Tooltip(
    message: tip,
    child: Material(
      color: r.card,
      shape: CircleBorder(side: BorderSide(color: r.line, width: 1.4)),
      elevation: 2,
      shadowColor: Colors.black26,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: c, size: size * .5),
        ),
      ),
    ),
  );

  Widget _top(RC r, Deal d) {
    final w = MediaQuery.sizeOf(context).width;
    final t = (_drag.dx / 120).clamp(-1.0, 1.0);
    return GestureDetector(
      onPanUpdate: (u) => setState(() => _drag += u.delta),
      onPanEnd: (e) {
        final vx = e.velocity.pixelsPerSecond.dx;
        if (_drag.dx > 110 || vx > 900) {
          _decide(1);
        } else if (_drag.dx < -110 || vx < -900) {
          _decide(-1);
        } else if (_drag.dy < -140) {
          _decide(0, save: true);
        } else {
          setState(() => _drag = Offset.zero);
        }
      },
      onTap: () => showProduct(context, d),
      child: Transform.translate(
        offset: _drag,
        child: Transform.rotate(
          angle: _drag.dx / w * .35,
          child: Stack(
            children: [
              _card(r, d),
              if (t > 0)
                Positioned(
                  left: 22,
                  top: 26,
                  child: _stamp('LIKE', r.green, -.25, t),
                ),
              if (t < 0)
                Positioned(
                  right: 22,
                  top: 26,
                  child: _stamp('NOPE', r.pink, .25, -t),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stamp(String s, Color c, double angle, double o) => Opacity(
    opacity: o,
    child: Transform.rotate(
      angle: angle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          border: Border.all(color: c, width: 3),
          borderRadius: BorderRadius.circular(10),
          color: Colors.white.withValues(alpha: .85),
        ),
        child: Text(
          s,
          style: TextStyle(
            color: c,
            fontSize: 28,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
          ),
        ),
      ),
    ),
  );

  Widget _card(RC r, Deal d, {bool interactive = true}) => AspectRatio(
    aspectRatio: .68,
    child: Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: r.field,
        boxShadow: [
          BoxShadow(
            color: Rang.ink.withValues(alpha: .18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DealImage(d.image, cacheWidth: 700),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [.55, 1],
                colors: [Colors.transparent, Color(0xE6140F23)],
              ),
            ),
          ),
          Positioned(left: 14, top: 14, child: OffBadge(d.off)),
          if (d.lowStock)
            Positioned(right: 14, top: 14, child: Tag.urgent(d.stockTag)),
          Positioned(
            left: 18,
            right: 18,
            bottom: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Store.i.brandName(d.brand).toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w800,
                    fontSize: 11.5,
                    letterSpacing: .8,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  d.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      rupees(d.price),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      plain(d.was),
                      style: const TextStyle(
                        color: Colors.white60,
                        decoration: TextDecoration.lineThrough,
                        decorationColor: Colors.white60,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// "Tuned to you": shown after a deck, with what the app learned.
class TunedView extends StatelessWidget {
  final int liked;
  final VoidCallback onDone;
  final String button;
  const TunedView({
    super.key,
    required this.liked,
    required this.onDone,
    this.button = 'See my Home',
  });
  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    final likes = Taste.topLikes();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 38,
              backgroundColor: r.soft,
              child: Icon(Icons.auto_awesome, color: r.pink, size: 36),
            ),
            const SizedBox(height: 18),
            Text(
              'Your Home is tuned to you',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 22,
                color: r.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              liked == 0
                  ? 'Nothing caught your eye. We\'ll show a different mix next time.'
                  : 'Deals like the ones you liked now come first. It keeps learning from what you save and open.',
              textAlign: TextAlign.center,
              style: TextStyle(color: r.muted, height: 1.4),
            ),
            if (likes.isNotEmpty) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final l in likes)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: r.soft,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        l,
                        style: TextStyle(
                          color: r.pink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Rang.pink,
                foregroundColor: Colors.white,
                minimumSize: const Size(220, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: onDone,
              child: Text(
                button,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Today's picks, opened from the card on Home.
Future<void> openTodaysPicks(BuildContext context, [List<Deal>? deck]) async {
  final deals = deck ?? Taste.dailyDeck(Store.i.deals, Prefs.gender);
  await Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _PicksScreen(deals: deals),
    ),
  );
}

class _PicksScreen extends StatefulWidget {
  final List<Deal> deals;
  const _PicksScreen({required this.deals});
  @override
  State<_PicksScreen> createState() => _PicksScreenState();
}

class _PicksScreenState extends State<_PicksScreen> {
  int? _liked;

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    return Scaffold(
      backgroundColor: r.bg,
      appBar: AppBar(
        backgroundColor: r.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Today\'s picks',
          style: TextStyle(fontWeight: FontWeight.w800, color: r.ink),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: _liked != null
                ? TunedView(
                    liked: _liked!,
                    onDone: () => Navigator.pop(context),
                  )
                : SwipeDeck(
                    deals: widget.deals,
                    onFinished: (n) async {
                      await Taste.markDoneToday();
                      setupRevision.value++; // Home re-orders
                      if (mounted) setState(() => _liked = n);
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
