import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'alerts.dart';
import 'data.dart';
import 'swipe.dart';
import 'taste.dart';
import 'ui.dart';

/// Bumped when setup is finished again from Profile, so Home picks up the
/// new choices (who you shop for) without restarting the app.
/// Phones get a notifications step; the web version has no notifications
/// (SHOW_NOTIFY_STEP turns it on in a web build for previews).
const _notifyStep = !kIsWeb || bool.fromEnvironment('SHOW_NOTIFY_STEP');

final setupRevision = ValueNotifier<int>(0);

/// First-run setup: welcome → who you shop for → brands to follow →
/// notifications (Android only). Also opened from Profile to change choices.
class Onboarding extends StatefulWidget {
  /// Called when finished on first run; when null the screen just closes.
  final VoidCallback? onDone;
  const Onboarding({super.key, this.onDone});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  late final bool _rerun = widget.onDone == null;
  // from Profile the welcome page isn't needed: start at "who"
  late int _page = _rerun ? 1 : 0;
  late final _pages = PageController(initialPage: _page);
  late String _gender = Prefs.gender;

  int get _count => _notifyStep ? 5 : 4;
  static const _deckPage = 2;
  List<Deal>? _deck; // built when the deck page opens
  int? _liked; // set when the deck is finished

  @override
  void initState() {
    super.initState();
    Store.i.addListener(_on);
  }

  @override
  void dispose() {
    Store.i.removeListener(_on);
    _pages.dispose();
    super.dispose();
  }

  void _on() => setState(() {});

  void _next() {
    if (_page >= _count - 1) {
      _finish();
      return;
    }
    _pages.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _finish() async {
    await Prefs.setGender(_gender);
    await Prefs.setOnboarded();
    setupRevision.value++;
    if (!mounted) return;
    if (widget.onDone != null) {
      widget.onDone!();
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    final welcome = _page == 0 && !_rerun;
    return Scaffold(
      backgroundColor: welcome ? Rang.ink : r.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      if (_page > (_rerun ? 1 : 0))
                        IconButton(
                          onPressed: () => _pages.previousPage(
                            duration: const Duration(milliseconds: 320),
                            curve: Curves.easeOutCubic,
                          ),
                          icon: Icon(Icons.arrow_back, color: r.ink),
                        )
                      else if (_rerun)
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: Icon(Icons.close, color: r.ink),
                        ),
                      const Spacer(),
                      if (!_rerun)
                        TextButton(
                          onPressed: _finish,
                          child: Text(
                            'Skip',
                            style: TextStyle(
                              color: welcome ? Colors.white70 : r.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    physics: const NeverScrollableScrollPhysics(),
                    onPageChanged: (i) => setState(() {
                      _page = i;
                      // build the deck for the chosen "shop for"
                      if (i == _deckPage && _liked == null) _deck = null;
                    }),
                    children: [
                      _welcome(),
                      _who(r),
                      _swipe(r),
                      _brands(r),
                      if (_notifyStep) _notify(r),
                    ],
                  ),
                ),
                _bottom(r, welcome),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottom(RC r, bool welcome) {
    final last = _page >= _count - 1;
    final deckOpen = _page == _deckPage && _liked == null;
    final label = welcome
        ? 'Get started'
        : last
        ? (!_notifyStep || _rerun ? 'Done' : 'Allow notifications')
        : 'Next';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = _rerun ? 1 : 0; i < _count; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _page ? 20 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: i == _page
                        ? (welcome ? Colors.white : r.pink)
                        : (welcome ? Colors.white24 : r.line),
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          // the deck has its own buttons: just offer to skip it
          if (deckOpen)
            TextButton(
              onPressed: _next,
              child: Text(
                'Skip this step',
                style: TextStyle(color: r.muted, fontWeight: FontWeight.w600),
              ),
            )
          else if (_page == _deckPage)
            const SizedBox(height: 48)
          else
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Rang.pink,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                onPressed: () async {
                  if (last && _notifyStep && !_rerun)
                    await Alerts.askPermission();
                  _next();
                },
                child: Text(label),
              ),
            ),
          if (last && _notifyStep && !_rerun)
            TextButton(
              onPressed: _finish,
              child: Text(
                'Not now',
                style: TextStyle(color: r.muted, fontWeight: FontWeight.w600),
              ),
            )
          else
            const SizedBox(height: 48),
        ],
      ),
    );
  }

  Widget _title(RC r, String t, String sub) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t,
          style: TextStyle(
            fontSize: 26,
            height: 1.15,
            fontWeight: FontWeight.w800,
            color: r.ink,
          ),
        ),
        const SizedBox(height: 8),
        Text(sub, style: TextStyle(fontSize: 15, height: 1.4, color: r.muted)),
      ],
    ),
  );

  // ---------------------------------------------------------------- pages

  Widget _welcome() {
    final s = Store.i;
    final brands = s.brands.isEmpty ? 100 : s.brands.length;
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: const Color(0xFFFF8FB8), size: 21),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Image.asset('assets/icon/rounded.png', width: 88),
          ),
          const SizedBox(height: 22),
          Text(
            'SALE MELA',
            style: GoogleFonts.baloo2(
              color: Colors.white,
              fontSize: 44,
              height: 1,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Every sale from $brands Pakistani clothing brands, in one place.',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 17,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 32),
          point(
            Icons.bolt_rounded,
            'Prices checked with each brand every 20 minutes',
          ),
          point(
            Icons.notifications_active_outlined,
            'Know the moment your favourite brand\'s sale starts',
          ),
          point(
            Icons.favorite_border,
            'Save items and hear when their price drops',
          ),
        ],
      ),
    );
  }

  Widget _who(RC r) {
    const options = [
      ('Women', 'Women', Icons.woman_rounded),
      ('Men', 'Men', Icons.man_rounded),
      ('Kids', 'Kids', Icons.child_care_rounded),
      ('All', 'Everyone', Icons.groups_rounded),
    ];
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _title(
          r,
          'Who do you shop for?',
          'Home shows these first. You can switch any time from the top of Home.',
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.25,
            children: [
              for (final (value, label, icon) in options)
                _choice(
                  r,
                  on: _gender == value,
                  onTap: () => setState(() => _gender = value),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 38,
                        color: _gender == value ? r.pink : r.ink,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        label,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: r.ink,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _swipe(RC r) {
    if (_liked != null) {
      return TunedView(liked: _liked!, button: 'Next', onDone: _next);
    }
    if (_deck == null && Store.i.deals.isNotEmpty) {
      _deck = Taste.starterDeck(Store.i.deals, _gender);
    }
    return Column(
      children: [
        _title(
          r,
          'Swipe to show your style',
          'Right if you like it, left if not. Your Home will show more of what you like.',
        ),
        Expanded(
          child: SwipeDeck(
            deals: _deck ?? const [],
            onFinished: (n) async {
              await Taste.markDoneToday();
              if (mounted) setState(() => _liked = n);
            },
          ),
        ),
      ],
    );
  }

  Widget _choice(
    RC r, {
    required bool on,
    required VoidCallback onTap,
    required Widget child,
  }) => Material(
    color: on ? r.soft : r.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: on ? r.pink : r.line, width: on ? 2 : 1.4),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: child,
    ),
  );

  Widget _brands(RC r) {
    final s = Store.i;
    final favs = Prefs.favBrands;
    final list = [...s.brands]
      ..sort((a, b) {
        if (a.hasSale != b.hasSale) return a.hasSale ? -1 : 1;
        return a.name.compareTo(b.name);
      });
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _title(
            r,
            'Follow your favourite brands',
            favs.isEmpty
                ? 'We\'ll let you know when their sale starts or prices drop further.'
                : '${favs.length} followed. We\'ll let you know when their sale starts.',
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 120,
              mainAxisSpacing: 10,
              crossAxisSpacing: 8,
              childAspectRatio: .78,
            ),
            delegate: SliverChildBuilderDelegate((c, i) {
              if (list.isEmpty) return const _BrandSkeleton();
              final b = list[i];
              final on = favs.contains(b.id);
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () async {
                  await Prefs.toggleFavBrand(b.id);
                  setState(() {});
                },
                child: Column(
                  children: [
                    const SizedBox(height: 6),
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: on ? r.pink : Colors.transparent,
                              width: 2.4,
                            ),
                          ),
                          child: Monogram(b.id, b.name, size: 58),
                        ),
                        if (on)
                          Positioned(
                            right: -2,
                            bottom: -2,
                            child: Container(
                              decoration: BoxDecoration(
                                color: r.pink,
                                shape: BoxShape.circle,
                                border: Border.all(color: r.bg, width: 2),
                              ),
                              padding: const EdgeInsets.all(2),
                              child: const Icon(
                                Icons.check,
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      b.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.2,
                        fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                        color: r.ink,
                      ),
                    ),
                    if (b.hasSale)
                      Text(
                        'Up to ${b.maxOff}% off',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: r.pink,
                        ),
                      ),
                  ],
                ),
              );
            }, childCount: list.isEmpty ? 12 : list.length),
          ),
        ),
      ],
    );
  }

  Widget _notify(RC r) {
    final favs = Prefs.favBrands;
    final example =
        Store.i.brands
            .where((b) => favs.contains(b.id) && b.onSale > 0)
            .firstOrNull ??
        Store.i.brands.where((b) => b.onSale > 0).firstOrNull;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _title(
          r,
          'Don\'t miss a sale',
          'Allow notifications and we\'ll tell you when a brand you follow starts a sale, '
              'or a saved item drops in price or is about to sell out.',
        ),
        // what an alert looks like
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: r.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: r.line),
              boxShadow: [
                BoxShadow(
                  color: Rang.ink.withValues(alpha: .08),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset('assets/icon/rounded.png', width: 38),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sale Mela · now',
                        style: TextStyle(fontSize: 11.5, color: r.muted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${example?.name ?? 'Zeen'} sale is live!',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: r.ink,
                        ),
                      ),
                      Text(
                        '${plain(example?.onSale ?? 1200)} items on sale, up to ${example?.maxOff ?? 50}% off.',
                        style: TextStyle(color: r.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: [
              Icon(Icons.verified_user_outlined, size: 18, color: r.green),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Only about brands you follow and items you save. Turn them off any time in Profile.',
                  style: TextStyle(color: r.muted, fontSize: 13, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BrandSkeleton extends StatelessWidget {
  const _BrandSkeleton();
  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    return Shimmer(
      child: Column(
        children: [
          const SizedBox(height: 9),
          CircleAvatar(radius: 29, backgroundColor: r.field),
          const SizedBox(height: 10),
          Container(
            width: 60,
            height: 10,
            decoration: BoxDecoration(
              color: r.field,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ],
      ),
    );
  }
}
