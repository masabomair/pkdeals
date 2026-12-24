import 'dart:ui' show PointerDeviceKind;

import 'analytics.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:share_plus/share_plus.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data.dart';
import 'live.dart';
import 'report.dart';
import 'taste.dart';
import 'viewer.dart';

/// Content never gets wider than this on big screens; it is centred instead.
const double maxContentWidth = 1240;

/// Centres a screen's content and caps its width on laptops and PCs.
class Centered extends StatelessWidget {
  final Widget child;
  const Centered({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: maxContentWidth),
      child: child,
    ),
  );
}

// ---------------------------------------------------------------- "Rang" theme

class Rang {
  static const pink = Color(0xFFD4246B);
  static const ink = Color(0xFF1F1A3D);
  static const soft = Color(0xFFFBE9F0);
  static const green = Color(0xFF138A55);
  static const line = Color(0xFFEEE6EF);
  static const muted = Color(0xFF6F6A82);
  static const field = Color(0xFFF3F1F7);

  // dark mode
  static const dBg = Color(0xFF14111F);
  static const dCard = Color(0xFF1F1A30);
  static const dPink = Color(0xFFFF5C9A);
  static const dSoft = Color(0xFF3A1F33);
  static const dLine = Color(0xFF2E2840);
  static const dMuted = Color(0xFFA9A3BD);
  static const dGreen = Color(0xFF4CCB8C);
}

/// Colours that change with light/dark mode.
class RC {
  final bool dark;
  const RC(this.dark);
  factory RC.of(BuildContext c) =>
      RC(Theme.of(c).brightness == Brightness.dark);
  Color get pink => dark ? Rang.dPink : Rang.pink;
  Color get ink => dark ? const Color(0xFFF1EEF8) : Rang.ink;
  Color get bg => dark ? Rang.dBg : Colors.white;
  Color get card => dark ? Rang.dCard : Colors.white;
  Color get soft => dark ? Rang.dSoft : Rang.soft;
  Color get line => dark ? Rang.dLine : Rang.line;
  Color get muted => dark ? Rang.dMuted : Rang.muted;
  Color get field => dark ? Rang.dCard : Rang.field;
  Color get green => dark ? Rang.dGreen : Rang.green;
  Color get chipOn => dark ? const Color(0xFFF1EEF8) : Rang.ink;
  Color get chipOnText => dark ? Rang.ink : Colors.white;
}

ThemeData rangTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final base = ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Rang.pink,
      brightness: b,
      primary: dark ? Rang.dPink : Rang.pink,
      surface: dark ? Rang.dBg : Colors.white,
    ),
    scaffoldBackgroundColor: dark ? Rang.dBg : Colors.white,
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dark ? Rang.dBg : Colors.white,
      showDragHandle: true,
    ),
    navigationBarTheme: NavigationBarThemeData(
      // minimal: no pill behind the selected tab, label only under it
      backgroundColor: dark ? Rang.dBg : Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: Colors.transparent,
      height: 56,
      labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 11,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: s.contains(WidgetState.selected)
              ? (dark ? Rang.dPink : Rang.pink)
              : null,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: 24,
          color: s.contains(WidgetState.selected)
              ? (dark ? Rang.dPink : Rang.pink)
              : (dark ? Rang.dMuted : Rang.muted),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------- brand badge

const _monoColors = [
  Color(0xFF0B5D3B),
  Color(0xFFB5121B),
  Color(0xFF3B2A6B),
  Color(0xFF9C6B2F),
  Color(0xFF1D1D1D),
  Color(0xFF2B4C7E),
  Color(0xFF5A3B22),
  Color(0xFFC1440E),
  Color(0xFF7A1E5A),
  Color(0xFF1F6F78),
  Color(0xFF4E5B1F),
  Color(0xFF6B2E2E),
];

String initials(String name) {
  final words = RegExp(r'[A-Za-z]+')
      .allMatches(name)
      .map((m) => m.group(0)!)
      .where((w) => !const {'by', 'of', 'the', 'and'}.contains(w.toLowerCase()))
      .toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) {
    // first letter + next consonant (Monark → MN, Mohagni → MH) so badges differ
    final w = words[0];
    final c = RegExp(r'[^aeiouAEIOU]').firstMatch(w.substring(1));
    return (w[0] + (c?.group(0) ?? (w.length > 1 ? w[1] : ''))).toUpperCase();
  }
  return (words[0][0] + words[1][0]).toUpperCase();
}

class Monogram extends StatelessWidget {
  final String id, name;
  final double size;
  final bool ring, grey;
  const Monogram(
    this.id,
    this.name, {
    super.key,
    this.size = 44,
    this.ring = false,
    this.grey = false,
  });

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    final color = grey
        ? const Color(0xFF9AA0A8)
        : _monoColors[id.hashCode.abs() % _monoColors.length];
    final letters = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(
        initials(name),
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.3,
        ),
      ),
    );
    // the brand's own icon when we have one; letters while it loads or if it fails
    final brand = Store.i.brandById[id];
    Widget badge = letters;
    if (brand != null && brand.hasLogo) {
      badge = ClipOval(
        child: SizedBox(
          width: size,
          height: size,
          child: CachedNetworkImage(
            imageUrl: brand.logoUrl,
            fit: BoxFit.cover,
            memCacheWidth: (size * 3).round(),
            fadeInDuration: const Duration(milliseconds: 120),
            placeholder: (_, _) => letters,
            errorWidget: (_, _, _) => letters,
            color: grey ? Colors.white.withValues(alpha: .45) : null,
            colorBlendMode: grey ? BlendMode.lighten : null,
          ),
        ),
      );
      if (!grey) {
        badge = DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: r.line),
          ),
          position: DecorationPosition.foreground,
          child: badge,
        );
      }
    }
    if (!ring) return badge;
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: r.pink, width: 2.2),
      ),
      child: badge,
    );
  }
}

// ---------------------------------------------------------------- chips

class PillChip extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback onTap;
  final Widget? leading;
  const PillChip(
    this.label, {
    super.key,
    required this.on,
    required this.onTap,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    return Material(
      color: on ? r.chipOn : Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(color: on ? r.chipOn : r.line, width: 1.2),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 6)],
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: on ? r.chipOnText : r.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class GenderSwitch extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const GenderSwitch({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: r.field,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final g in whoOptions)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(g),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: value == g ? r.chipOn : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    g,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: value == g ? r.chipOnText : r.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- deal card + grid

class DealCard extends StatefulWidget {
  final Deal deal;
  final bool showBrand;
  final String? status; // e.g. "Price dropped" on Saved
  final VoidCallback? onSavedChanged;
  const DealCard({
    super.key,
    required this.deal,
    this.showBrand = true,
    this.status,
    this.onSavedChanged,
  });
  @override
  State<DealCard> createState() => _DealCardState();
}

class _DealCardState extends State<DealCard> {
  @override
  Widget build(BuildContext context) {
    final d = widget.deal;
    final r = RC.of(context);
    final saved = Prefs.isSaved(d.id);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => showProduct(
          context,
          d,
          onSavedChanged: () {
            setState(() {});
            widget.onSavedChanged?.call();
          },
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DealImage(d.image),
                    Positioned(left: 8, top: 8, child: OffBadge(d.off)),
                    if (d.lowStock)
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: Tag.urgent(d.stockTag),
                      )
                    else if (d.isNew)
                      const Positioned(left: 8, bottom: 8, child: Tag('NEW')),
                    if (widget.status != null)
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: Tag(widget.status!),
                      ),
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Material(
                        color: Colors.white.withValues(alpha: .92),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () async {
                            await Prefs.toggleSaved(d);
                            setState(() {});
                            widget.onSavedChanged?.call();
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(
                              saved ? Icons.favorite : Icons.favorite_border,
                              size: 18,
                              color: saved ? Rang.pink : Rang.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 7),
            if (widget.showBrand)
              Text(
                Store.i.brandName(d.brand).toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: .6,
                  fontWeight: FontWeight.w800,
                  color: r.muted,
                ),
              ),
            Text(
              d.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: r.ink,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  rupees(d.price),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: r.ink,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    plain(d.was),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: r.muted,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              'Save ${rupees(d.saving)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: r.green,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DealImage extends StatelessWidget {
  final String? url;
  final BoxFit fit;
  final int cacheWidth;
  const DealImage(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.cacheWidth = 600,
  });
  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    if (url == null) return ColoredBox(color: r.field);
    return CachedNetworkImage(
      imageUrl: url!,
      fit: fit,
      memCacheWidth: cacheWidth,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (_, _) => ColoredBox(color: r.field),
      errorWidget: (_, _, _) => ColoredBox(
        color: r.field,
        child: Icon(Icons.image_not_supported_outlined, color: r.muted),
      ),
    );
  }
}

class OffBadge extends StatelessWidget {
  final int off;
  const OffBadge(this.off, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: RC.of(context).pink,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Text(
      '-$off%',
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w800,
        fontSize: 12,
      ),
    ),
  );
}

class Tag extends StatelessWidget {
  final String text;
  final Color bg, fg;
  const Tag(this.text, {super.key, this.bg = Colors.white, this.fg = Rang.ink});

  /// Saffron "LAST SIZE" / "2 SIZES LEFT".
  const Tag.urgent(this.text, {super.key})
    : bg = const Color(0xFFF2A93B),
      fg = Rang.ink;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: fg,
        fontWeight: FontWeight.w800,
        fontSize: 10,
        letterSpacing: .5,
      ),
    ),
  );
}

/// Lazily built two-column grid; grows by 60 as you scroll.
class DealGrid extends StatelessWidget {
  final List<Deal> deals;
  final int limit;
  final bool showBrand;
  final VoidCallback? onSavedChanged;
  const DealGrid({
    super.key,
    required this.deals,
    required this.limit,
    this.showBrand = true,
    this.onSavedChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      sliver: SliverGrid(
        gridDelegate: _gridShape(context),
        delegate: SliverChildBuilderDelegate(
          (c, i) => DealCard(
            deal: deals[i],
            showBrand: showBrand,
            onSavedChanged: onSavedChanged,
          ),
          childCount: deals.length < limit ? deals.length : limit,
        ),
      ),
    );
  }
}

SliverGridDelegate _gridShape(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width.clamp(0.0, maxContentWidth);
  return SliverGridDelegateWithFixedCrossAxisCount(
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
  );
}

// ---------------------------------------------------------------- loading placeholders

/// Gently pulses its child while something loads.
class Shimmer extends StatefulWidget {
  final Widget child;
  const Shimmer({super.key, required this.child});
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(
      begin: .45,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
    child: widget.child,
  );
}

/// A grey bar standing in for a line of text.
class SkeletonBar extends StatelessWidget {
  final double width, height;
  const SkeletonBar({super.key, required this.width, this.height = 11});
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: RC.of(context).field,
      borderRadius: BorderRadius.circular(6),
    ),
  );
}

/// Placeholder grid shaped like deal cards, shown while deals load.
class DealGridSkeleton extends StatelessWidget {
  const DealGridSkeleton({super.key});
  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      sliver: SliverGrid(
        gridDelegate: _gridShape(context),
        delegate: SliverChildBuilderDelegate(
          (c, i) => Shimmer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: r.field,
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                const SkeletonBar(width: 56, height: 9),
                const SizedBox(height: 7),
                const SkeletonBar(width: double.infinity),
                const SizedBox(height: 7),
                const SkeletonBar(width: 90, height: 14),
                const SizedBox(height: 7),
                const SkeletonBar(width: 70, height: 9),
              ],
            ),
          ),
          childCount: 6,
        ),
      ),
    );
  }
}

/// Placeholder rows shaped like the brand list.
class BrandListSkeleton extends StatelessWidget {
  const BrandListSkeleton({super.key});
  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    return SliverList.builder(
      itemCount: 8,
      itemBuilder: (c, i) => Shimmer(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(radius: 22, backgroundColor: r.field),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBar(width: 130, height: 13),
                    SizedBox(height: 8),
                    SkeletonBar(width: 90, height: 10),
                  ],
                ),
              ),
              const SkeletonBar(width: 64, height: 30),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- product preview

const _colorSwatch = <String, Color>{
  'Black': Color(0xFF1B1B1B),
  'White': Color(0xFFFFFFFF),
  'Beige': Color(0xFFE6D5B8),
  'Grey': Color(0xFF9E9E9E),
  'Brown': Color(0xFF7B4A2A),
  'Red': Color(0xFFD32F2F),
  'Maroon': Color(0xFF7B1C2E),
  'Pink': Color(0xFFEC7FA9),
  'Purple': Color(0xFF8E5CC4),
  'Blue': Color(0xFF2F6BD8),
  'Green': Color(0xFF3E8E41),
  'Yellow': Color(0xFFF2C230),
  'Orange': Color(0xFFF07F2E),
  'Multi': Color(0x00000000),
};
List<String> get colorNames => _colorSwatch.keys.toList();

class Swatch extends StatelessWidget {
  final String name;
  final double size;
  final bool on;
  const Swatch(this.name, {super.key, this.size = 26, this.on = false});
  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: on ? r.ink : Colors.transparent, width: 2),
      ),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: name == 'Multi' ? null : _colorSwatch[name],
          gradient: name == 'Multi'
              ? const SweepGradient(
                  colors: [
                    Color(0xFFD32F2F),
                    Color(0xFFF2C230),
                    Color(0xFF3E8E41),
                    Color(0xFF2F6BD8),
                    Color(0xFF8E5CC4),
                    Color(0xFFD32F2F),
                  ],
                )
              : null,
          border: Border.all(color: Colors.black.withValues(alpha: .12)),
        ),
      ),
    );
  }
}

/// Wide screens (laptop, PC, tablet landscape) get dialogs instead of bottom sheets.
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

Future<void> showProduct(
  BuildContext context,
  Deal d, {
  VoidCallback? onSavedChanged,
}) {
  if (isWide(context)) {
    return showDialog(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: RC.of(c).bg,
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: ProductSheet(
            deal: d,
            onSavedChanged: onSavedChanged,
            wide: true,
          ),
        ),
      ),
    );
  }
  // phones: a full-screen page, the photo running up to the top edge
  return Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ProductSheet(deal: d, onSavedChanged: onSavedChanged),
    ),
  );
}

class ProductSheet extends StatefulWidget {
  final Deal deal;
  final VoidCallback? onSavedChanged;
  final bool wide;
  const ProductSheet({
    super.key,
    required this.deal,
    this.onSavedChanged,
    this.wide = false,
  });
  @override
  State<ProductSheet> createState() => _ProductSheetState();
}

class _ProductSheetState extends State<ProductSheet> {
  /// The first photo exactly as before: the card's copy at once, the
  /// brand's sharper copy faded in on top once it has fully arrived.
  Widget _mainPhoto(Deal d, String? sharp) => Stack(
    fit: StackFit.expand,
    children: [
      DealImage(d.image, cacheWidth: 900, fit: BoxFit.cover),
      if (sharp != null && sharp != d.image)
        CachedNetworkImage(
          imageUrl: sharp,
          fit: BoxFit.cover,
          memCacheWidth: 900,
          fadeInDuration: const Duration(milliseconds: 250),
          // nothing while it downloads: the card photo stays visible
          placeholder: (_, _) => const SizedBox.shrink(),
          errorWidget: (_, _, _) => const SizedBox.shrink(),
        ),
    ],
  );

  LiveInfo? live;
  bool checking = !kIsWeb;
  int page = 0;

  /// Photos 2 and 3, from our own data or the live check, whichever answers
  /// first. Kept once set, so a photo never reloads while it's being viewed.
  List<String> more = const [];

  /// Width ÷ height of the first photo, so the photo area fits it exactly
  /// (tall model shots get a tall frame, square flat-lays a square one).
  double? _ratio;
  String? _measured;

  void _measure(String url) {
    if (_measured == url) return;
    _measured = url;
    CachedNetworkImageProvider(url)
        .resolve(ImageConfiguration.empty)
        .addListener(
          ImageStreamListener((info, _) {
            final w = info.image.width, h = info.image.height;
            if (h <= 0) return;
            // may arrive during build (photo already cached): wait a frame
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _ratio = w / h);
            });
          }, onError: (_, _) {}),
        );
  }

  @override
  void initState() {
    super.initState();
    Taste.opened(widget.deal); // a small hint about taste
    Track.event('product_open', {'brand': widget.deal.brand});
    morePhotos(widget.deal).then((v) {
      if (mounted && more.isEmpty && v.isNotEmpty) setState(() => more = v);
    });
    liveCheck(widget.deal).then((v) {
      if (!mounted) return;
      setState(() {
        live = v;
        if (more.isEmpty && v != null) {
          more = v.images.skip(1).take(2).toList();
        }
        checking = false;
      });
      // sold out or no longer discounted: drop it from the lists right away
      if (v != null && (!v.inStock || !v.onSale))
        Store.i.markGone(widget.deal.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.deal;
    final lv = live;
    final price = (lv != null && lv.onSale) ? lv.price! : d.price;
    final was = (lv != null && lv.onSale) ? lv.was! : d.was;
    final sizes = (lv != null && lv.inStock && lv.sizes.isNotEmpty)
        ? lv.sizes
        : d.sizes;
    // the main photo: the card's copy at once (already downloaded), and the
    // brand's sharper copy faded in on top once it has fully arrived; then up
    // to 2 more photos (3 in all), to swipe through
    final sharp = (lv != null && lv.images.isNotEmpty) ? lv.images.first : null;
    final images = [
      if (sharp != null) sharp else if (d.image != null) d.image!,
      ...more,
    ];
    final r = RC.of(context);
    final brand = Store.i.brandName(d.brand);
    final saved = Prefs.isSaved(d.id);
    final h = MediaQuery.sizeOf(context).height;
    final facts = [
      d.category,
      if (d.fabric != null) d.fabric!,
      if (d.pieces != null) '${d.pieces} Piece',
      if (d.kind != null && d.kind != 'Other') d.kind!,
      d.forLabel,
    ];
    // phones: the page is full screen, so keep buttons below the status bar
    final topInset = widget.wide ? 0.0 : MediaQuery.paddingOf(context).top;
    Widget image(double height) => Stack(
      children: [
        SizedBox(
          height: height,
          width: double.infinity,
          // the main photo; tap to see it full screen
          child: GestureDetector(
            onTap: images.isEmpty
                ? null
                : () => openViewer(context, images, start: page),
            child: images.length > 1
                ? PageView.builder(
                    // a mouse can drag it too, not only a finger
                    scrollBehavior: ScrollConfiguration.of(context).copyWith(
                      scrollbars: false,
                      dragDevices: PointerDeviceKind.values.toSet(),
                    ),
                    itemCount: images.length,
                    onPageChanged: (i) => setState(() => page = i),
                    itemBuilder: (_, i) => i == 0
                        ? _mainPhoto(d, sharp)
                        : CachedNetworkImage(
                            imageUrl: images[i],
                            fit: BoxFit.cover,
                            memCacheWidth: 900,
                            fadeInDuration: const Duration(milliseconds: 200),
                            placeholder: (_, _) => ColoredBox(color: r.field),
                            errorWidget: (_, _, _) =>
                                ColoredBox(color: r.field),
                          ),
                  )
                : _mainPhoto(d, sharp),
          ),
        ),
        Positioned(
          right: 12,
          top: 12 + topInset,
          child: Row(
            children: [
              // share sits in the bottom bar on every screen size
              IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Rang.ink,
                ),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
                tooltip: 'Close',
              ),
            ],
          ),
        ),
        Positioned(
          right: 14,
          bottom: 14,
          child: GestureDetector(
            onTap: images.isEmpty
                ? null
                : () => openViewer(context, images, start: page),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.open_in_full, size: 14, color: Colors.white),
                  if (images.length > 1) ...[
                    const SizedBox(width: 5),
                    Text(
                      '${page + 1}/${images.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        Positioned(left: 14, top: 14 + topInset, child: OffBadge(d.off)),
        // compact status on the photo: new, in stock, what the price
        // history says (tap for details)
        Positioned(
          left: 12,
          right: 60,
          bottom: 12,
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (d.isNew) const Tag('NEW TODAY'),
              ..._pills(context, brand, d, price),
            ],
          ),
        ),
      ],
    );
    final info = Padding(
      padding: EdgeInsets.fromLTRB(
        widget.wide ? 28 : 20,
        widget.wide ? 28 : 16,
        20,
        8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Monogram(d.brand, brand, size: 26),
              const SizedBox(width: 8),
              Text(
                brand.toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  letterSpacing: .8,
                  fontSize: 12,
                  color: r.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            d.title,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: r.ink,
              height: 1.25,
            ),
          ),
          if (widget.wide) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  rupees(price),
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: r.ink,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  rupees(was),
                  style: TextStyle(
                    fontSize: 15,
                    color: r.muted,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'You save ${rupees(was - price)}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: r.green,
                fontSize: 14,
              ),
            ),
          ],
          _stockLine(context, brand, d),
          _inflatedNote(context, d, price),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in facts)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: r.soft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    f,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: r.pink,
                      fontSize: 12.5,
                    ),
                  ),
                ),
            ],
          ),
          if (d.colors.isNotEmpty) ...[
            const SizedBox(height: 18),
            _label(context, 'Colour'),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              children: [
                for (final c in d.colors)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Swatch(c, size: 20),
                      const SizedBox(width: 4),
                      Text(
                        c,
                        style: TextStyle(
                          color: r.ink,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
          if (sizes.isNotEmpty) ...[
            const SizedBox(height: 18),
            _label(context, 'Sizes in stock'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in sizes)
                  Container(
                    constraints: const BoxConstraints(minWidth: 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: r.line, width: 1.4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      s,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: r.ink,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Text(
            live != null
                ? 'Stock and price checked on $brand\'s site just now.'
                : 'Price checked ${ago(Store.i.updated)}. Check the final price on $brand\'s site.',
            style: TextStyle(fontSize: 12, color: r.muted),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: r.muted,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => reportProblem(context, d),
              icon: const Icon(Icons.flag_outlined, size: 17),
              label: const Text(
                'Report a problem',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
    final wideActions = SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: r.line)),
        ),
        child: Row(
          children: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(54, 52),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                side: BorderSide(color: r.line, width: 1.4),
              ),
              onPressed: () async {
                await Prefs.toggleSaved(d);
                setState(() {});
                widget.onSavedChanged?.call();
              },
              child: Icon(
                saved ? Icons.favorite : Icons.favorite_border,
                color: saved ? r.pink : r.ink,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(54, 52),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                side: BorderSide(color: r.line, width: 1.4),
              ),
              onPressed: () => shareDeal(d, price: price, was: was),
              child: Icon(Icons.share_outlined, color: r.ink),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: r.pink,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                onPressed: () => launchUrl(
                  Uri.parse(_shop(d)),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text('Shop on $brand', overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ),
      ),
    );
    final saveButton = OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(52, 52),
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        side: BorderSide(color: r.line, width: 1.4),
      ),
      onPressed: () async {
        await Prefs.toggleSaved(d);
        setState(() {});
        widget.onSavedChanged?.call();
      },
      child: Icon(
        saved ? Icons.favorite : Icons.favorite_border,
        color: saved ? r.pink : r.ink,
      ),
    );
    // phone: price stays pinned at the bottom next to Save and Shop
    final actions = widget.wide
        ? wideActions
        : SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: r.bg,
                border: Border(top: BorderSide(color: r.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            rupees(price),
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                              color: r.ink,
                            ),
                          ),
                        ),
                        const SizedBox(height: 1),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: plain(was),
                                  style: TextStyle(
                                    color: r.muted,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                                TextSpan(
                                  text: '  Save ${plain(was - price)}',
                                  style: TextStyle(
                                    color: r.green,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  saveButton,
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(52, 52),
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      side: BorderSide(color: r.line, width: 1.4),
                    ),
                    onPressed: () => shareDeal(d, price: price, was: was),
                    child: Icon(Icons.share_outlined, color: r.ink),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Shop on $brand',
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: r.pink,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(72, 52),
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => launchUrl(
                        Uri.parse(_shop(d)),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: const Icon(Icons.open_in_new, size: 22),
                    ),
                  ),
                ],
              ),
            ),
          );
    if (widget.wide) {
      // laptop / PC: photo on the left, details and buttons on the right
      final height = (h * 0.86).clamp(420.0, 720.0);
      return SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: height * 0.72, child: image(height)),
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: ListView(padding: EdgeInsets.zero, children: [info]),
                  ),
                  actions,
                ],
              ),
            ),
          ],
        ),
      );
    }
    // the photo area takes the photo's own shape: never cut off, no empty
    // bars (until the photo loads, a 3:4 frame)
    if (d.image != null) _measure(d.image!);
    final w = MediaQuery.sizeOf(context).width;
    final photoHeight = (w / (_ratio ?? 0.75)).clamp(w * 0.6, h * 0.78);
    return Scaffold(
      backgroundColor: r.bg,
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [image(photoHeight + topInset), info],
            ),
          ),
          actions,
        ],
      ),
    );
  }
}

extension on _ProductSheetState {
  /// One line under the price saying what the brand's site says right now.
  Widget _stockLine(BuildContext context, String brand, Deal d) {
    final r = RC.of(context);
    Widget line(IconData icon, String text, Color fg, Color bg) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
    final lv = live;
    // while checking, and when all is well, the pill on the photo says it
    if (checking || lv == null) return const SizedBox.shrink();
    Widget spaced(Widget w) =>
        Padding(padding: const EdgeInsets.only(top: 12), child: w);
    if (!lv.inStock) {
      return spaced(
        line(
          Icons.remove_shopping_cart_outlined,
          'Sold out on $brand\'s site right now.',
          const Color(0xFFB3261E),
          const Color(0xFFFDE7E7),
        ),
      );
    }
    if (!lv.onSale) {
      return spaced(
        line(
          Icons.info_outline,
          'No longer on sale: back to full price (${rupees(lv.price ?? d.was)}).',
          const Color(0xFF8A5300),
          const Color(0xFFFFF1D6),
        ),
      );
    }
    // the price moved since the last data round: worth a line
    if (lv.price != d.price) {
      return spaced(
        line(
          Icons.update,
          'Price updated to ${rupees(lv.price!)} on $brand\'s site just now.',
          r.green,
          r.green.withValues(alpha: .1),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  /// Small status pills on the photo: stock, and a price-history note when
  /// there is a good one. An inflated old price never gets a pill.
  List<Widget> _pills(BuildContext context, String brand, Deal d, int price) {
    final r = RC.of(context);
    final lv = live;
    Widget pill(Widget lead, String text, Color fg, String info) =>
        GestureDetector(
          onTap: () => showModalBottomSheet(
            context: context,
            builder: (c) => Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                      color: fg,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(info, style: TextStyle(color: r.ink, height: 1.4)),
                ],
              ),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .95),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                lead,
                const SizedBox(width: 4),
                Text(
                  text,
                  style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.w800,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        );
    const green = Color(0xFF138A55);
    return [
      if (checking)
        pill(
          const SizedBox(
            width: 10,
            height: 10,
            child: CircularProgressIndicator(
              strokeWidth: 1.6,
              color: Rang.muted,
            ),
          ),
          'Checking stock',
          Rang.muted,
          'Sale Mela is asking $brand\'s website whether this is still in stock.',
        )
      else if (lv != null && lv.inStock && lv.onSale)
        pill(
          const Icon(Icons.check, size: 13, color: green),
          'In stock',
          green,
          'Checked on $brand\'s website just now: in stock and on sale.',
        ),
      if (d.checkKind == 'd')
        pill(
          const Icon(Icons.south, size: 13, color: Rang.pink),
          'Price dropped',
          Rang.pink,
          'It was ${rupees(d.checkPrice ?? d.was)} earlier in this sale.',
        )
      else if (d.checkKind == 'l')
        pill(
          const Icon(Icons.star_rounded, size: 13, color: green),
          'Lowest price',
          green,
          'The lowest price Sale Mela has seen for this item in more than 2 weeks of tracking.',
        ),
    ];
  }

  /// Only when the old price looks inflated: a short, factual note.
  Widget _inflatedNote(BuildContext context, Deal d, int price) {
    if (d.checkKind != 'x') return const SizedBox.shrink();
    final r = RC.of(context);
    final ref = d.checkPrice ?? 0;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        price < ref
            ? 'Before the sale this sold for ${rupees(ref)}, so the saving is about '
                  '${((ref - price) * 100 / ref).round()}% (${rupees(ref - price)}).'
            : 'Before the sale this sold for ${rupees(ref)}.',
        style: TextStyle(color: r.muted, fontSize: 12.5, height: 1.4),
      ),
    );
  }
}

/// The product's link on the brand's site, tagged as coming from Sale Mela
/// (counted as a Shop tap).
String _shop(Deal d) {
  Track.event('shop_click', {'brand': d.brand, 'off': d.off});
  return tagged(d.url);
}

/// Shares the product with friends through WhatsApp or any app.
Future<void> shareDeal(Deal d, {int? price, int? was}) {
  final p = price ?? d.price, w = was ?? d.was;
  final off = w > 0 ? ((w - p) * 100 / w).round() : d.off;
  final brand = Store.i.brandName(d.brand);
  final text =
      '$brand: ${d.title}\n'
      '${rupees(p)} (was ${rupees(w)}, $off% off)\n'
      '${tagged(d.url, medium: 'share')}\n\n'
      'Found on Sale Mela, every sale from Pakistani brands in one app: '
      'https://masabomair.github.io/pkdeals/';
  Track.event('share', {'brand': d.brand});
  return SharePlus.instance.share(
    ShareParams(text: text, subject: '$brand: $off% off ${d.title}'),
  );
}

Widget _label(BuildContext context, String t) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: Text(
    t,
    style: TextStyle(
      fontWeight: FontWeight.w800,
      fontSize: 14,
      color: RC.of(context).ink,
    ),
  ),
);

// ---------------------------------------------------------------- filter sheet

const fabricOrder = [
  'Lawn',
  'Khaddar',
  'Cotton',
  'Cambric',
  'Silk',
  'Linen',
  'Karandi',
  'Velvet',
  'Chiffon',
  'Organza',
  'Net',
  'Jacquard',
  'Slub',
  'Dobby',
  'Viscose',
  'Wool',
  'Marina',
  'Twill',
  'Satin',
  'Georgette',
  'Crepe',
  'Denim',
  'Fleece',
  'Corduroy',
  'Jersey',
  'Interlock',
  'Wash & Wear',
  'Cross Hatch',
  'Blended',
  'Muslin',
  'Poplin',
];
const kindOrder = [
  'Suits & Sets',
  'Shirts & Tops',
  'Bottoms',
  'Outerwear',
  'Dupattas & Shawls',
];

/// Opens the filter sheet; returns the new filters, or null if dismissed.
Future<Filters?> showFilters(
  BuildContext context,
  Filters current,
  List<Deal> pool,
) {
  return showModalBottomSheet<Filters>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (_) => FilterSheet(start: current, pool: pool),
  );
}

class FilterSheet extends StatefulWidget {
  final Filters start;
  final List<Deal> pool;
  const FilterSheet({super.key, required this.start, required this.pool});
  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  late Filters f = widget.start.copy();
  bool allFabrics = false;
  bool allBrands = false;

  void _toggle<T>(Set<T> s, T v) =>
      setState(() => s.contains(v) ? s.remove(v) : s.add(v));

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    final count = widget.pool.where(f.matches).length;
    // price histogram for deals matching everything except price
    final buckets = List<int>.filled(priceSteps.length - 1, 0);
    for (final d in widget.pool) {
      if (!f.matches(d, ignorePrice: true)) continue;
      var i = priceSteps.lastIndexWhere((p) => d.price >= p);
      if (i >= buckets.length) i = buckets.length - 1;
      buckets[i]++;
    }
    final peak = buckets.fold<int>(1, (a, b) => b > a ? b : a);
    final fabrics = allFabrics ? fabricOrder : fabricOrder.take(8).toList();
    final brandList = Store.i.brands
        .where((b) => b.hasSale && !b.manual) // brands with items to filter
        .toList();
    final brands = allBrands ? brandList : brandList.take(10).toList();
    final maxLabel = f.maxStep == priceSteps.length - 1
        ? 'any'
        : rupees(priceSteps[f.maxStep]);

    Widget section(String title, Widget child, {String? note}) => Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: r.ink,
                ),
              ),
              const Spacer(),
              if (note != null)
                Text(
                  note,
                  style: TextStyle(
                    color: r.muted,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
            child: Row(
              children: [
                Text(
                  'Filters',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                    color: r.ink,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: f.count == 0 ? null : () => setState(f.clearSheet),
                  child: Text(
                    'Reset',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: f.count == 0 ? r.muted : r.pink,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: r.line),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              children: [
                section(
                  'Type',
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in const [
                        'Ready to Wear',
                        'Unstitched',
                        'Fragrance & Beauty',
                      ])
                        PillChip(
                          t == 'Ready to Wear' ? 'Ready to Wear (Pret)' : t,
                          on: f.types.contains(t),
                          onTap: () => _toggle(f.types, t),
                        ),
                    ],
                  ),
                ),
                section(
                  'Garment',
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final k in kindOrder)
                        PillChip(
                          k,
                          on: f.kinds.contains(k),
                          onTap: () => _toggle(f.kinds, k),
                        ),
                    ],
                  ),
                ),
                section(
                  'Pieces',
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in const [1, 2, 3])
                        PillChip(
                          '$p Piece',
                          on: f.pieces.contains(p),
                          onTap: () => _toggle(f.pieces, p),
                        ),
                    ],
                  ),
                ),
                section(
                  'Fabric',
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final x in fabrics)
                        PillChip(
                          x,
                          on: f.fabrics.contains(x),
                          onTap: () => _toggle(f.fabrics, x),
                        ),
                      if (!allFabrics)
                        ActionChip(
                          label: Text('+${fabricOrder.length - 8} more'),
                          onPressed: () => setState(() => allFabrics = true),
                          shape: const StadiumBorder(),
                        ),
                    ],
                  ),
                  note: f.fabrics.isEmpty
                      ? null
                      : '${f.fabrics.length} selected',
                ),
                section(
                  'Colour',
                  Wrap(
                    spacing: 6,
                    runSpacing: 8,
                    children: [
                      for (final c in colorNames)
                        Tooltip(
                          message: c,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => _toggle(f.colors, c),
                            child: Swatch(
                              c,
                              size: 30,
                              on: f.colors.contains(c),
                            ),
                          ),
                        ),
                    ],
                  ),
                  note: f.colors.isEmpty ? null : f.colors.join(', '),
                ),
                section(
                  'Price',
                  Column(
                    children: [
                      SizedBox(
                        height: 44,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var i = 0; i < buckets.length; i++)
                              Expanded(
                                child: Container(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 1.5,
                                  ),
                                  height: 4 + 40 * buckets[i] / peak,
                                  decoration: BoxDecoration(
                                    color: i >= f.minStep && i < f.maxStep
                                        ? r.pink.withValues(alpha: .55)
                                        : r.line,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(3),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      RangeSlider(
                        values: RangeValues(
                          f.minStep.toDouble(),
                          f.maxStep.toDouble(),
                        ),
                        min: 0,
                        max: (priceSteps.length - 1).toDouble(),
                        divisions: priceSteps.length - 1,
                        activeColor: r.pink,
                        inactiveColor: r.line,
                        onChanged: (v) => setState(() {
                          f.minStep = v.start.round();
                          f.maxStep = v.end.round();
                        }),
                      ),
                    ],
                  ),
                  note: '${rupees(priceSteps[f.minStep])} – $maxLabel',
                ),
                section(
                  'Discount',
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final o in const [0, 30, 50, 70])
                        PillChip(
                          o == 0 ? 'Any' : '$o%+ off',
                          on: f.minOff == o,
                          onTap: () => setState(() => f.minOff = o),
                        ),
                    ],
                  ),
                ),
                // kids' ages (not shown when shopping for women or men)
                if (f.gender != 'Women' && f.gender != 'Men')
                  section(
                    'Age (kids)',
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < ageBands.length; i++)
                          PillChip(
                            ageBands[i].$1,
                            on: f.ages.contains(i),
                            onTap: () => setState(
                              () => f.ages.contains(i)
                                  ? f.ages.remove(i)
                                  : f.ages.add(i),
                            ),
                          ),
                      ],
                    ),
                  ),
                section(
                  'Show only',
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      PillChip(
                        'Last chance',
                        on: f.lastChance,
                        onTap: () =>
                            setState(() => f.lastChance = !f.lastChance),
                      ),
                      PillChip(
                        'New today',
                        on: f.newOnly,
                        onTap: () => setState(() => f.newOnly = !f.newOnly),
                      ),
                    ],
                  ),
                ),
                if (widget.start.brand == null)
                  section(
                    'Brands',
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final b in brands)
                          PillChip(
                            b.name,
                            on: f.brands.contains(b.id),
                            onTap: () => _toggle(f.brands, b.id),
                          ),
                        if (!allBrands && brandList.length > 10)
                          ActionChip(
                            label: Text('+${brandList.length - 10} more'),
                            onPressed: () => setState(() => allBrands = true),
                            shape: const StadiumBorder(),
                          ),
                      ],
                    ),
                    note: f.brands.isEmpty
                        ? null
                        : '${f.brands.length} selected',
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: r.line)),
              ),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: r.pink,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                onPressed: count == 0 ? null : () => Navigator.pop(context, f),
                child: Text(
                  count == 0 ? 'No deals match' : 'Show ${plain(count)} deals',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
