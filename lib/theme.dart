import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Hisaab tokens that have no slot in [ColorScheme]: card surface, the amber
/// "needs details" and teal "money in" families, and the receipt paper.
class HisaabColors extends ThemeExtension<HisaabColors> {
  const HisaabColors({
    required this.card,
    required this.sheet,
    required this.muted,
    required this.amber,
    required this.onAmber,
    required this.amberC,
    required this.onAmberC,
    required this.teal,
    required this.tealC,
    required this.onTealC,
    required this.paper,
    required this.paperEdge,
    required this.onPaper,
    required this.paperMuted,
    required this.hl,
  });

  final Color card, sheet, muted;
  final Color amber, onAmber, amberC, onAmberC;
  final Color teal, tealC, onTealC;
  final Color paper, paperEdge, onPaper, paperMuted, hl;

  // v7 palette, the iOS system colours: grouped grey ground, white (or
  // #1C1C1E) content, blue ink, orange and green accents; the receipt paper
  // stays warm on purpose.
  static const light = HisaabColors(
    card: Color(0xFFFFFFFF),
    sheet: Color(0xFFFFFFFF),
    muted: Color(0xFF6C6C70),
    amber: Color(0xFFB25000),
    onAmber: Color(0xFFFFFFFF),
    amberC: Color(0xFFFFEFD9),
    onAmberC: Color(0xFF5A2A00),
    teal: Color(0xFF248A3D),
    tealC: Color(0xFFE3F7E8),
    onTealC: Color(0xFF0B4A1C),
    paper: Color(0xFFF4EEE2),
    paperEdge: Color(0xFFA69A84),
    onPaper: Color(0xFF352F25),
    paperMuted: Color(0xFF5E5646),
    hl: Color(0xFFFFE59A),
  );

  static const dark = HisaabColors(
    card: Color(0xFF1C1C1E),
    sheet: Color(0xFF1C1C1E),
    muted: Color(0xFF98989F),
    amber: Color(0xFFFF9F0A),
    onAmber: Color(0xFF000000),
    amberC: Color(0xFF3D2600),
    onAmberC: Color(0xFFFFD9A3),
    teal: Color(0xFF30D158),
    tealC: Color(0xFF0E3A1B),
    onTealC: Color(0xFFB5F2C4),
    paper: Color(0xFF26221B),
    paperEdge: Color(0xFF6F6655),
    onPaper: Color(0xFFE6DECF),
    paperMuted: Color(0xFFB8AE9C),
    hl: Color(0xFF5A4810),
  );

  // ponytail: nothing overrides or animates these tokens, so copyWith/lerp stay trivial.
  @override
  HisaabColors copyWith() => this;

  @override
  HisaabColors lerp(HisaabColors? other, double t) => t < .5 || other == null ? this : other;
}

/// Materials, split the way Apple's Liquid Glass design system splits them:
/// the content layer (cards, rows, chips, fields) is plain and opaque on a
/// grouped grey ground; Liquid Glass is only for the controls floating above
/// it (see Glass.liquid). [on] false is Settings › Glass effects off: those
/// controls turn solid too.
class HisaabGlass extends ThemeExtension<HisaabGlass> {
  const HisaabGlass({
    required this.on,
    required this.thin,
    required this.regular,
    required this.strong,
    required this.sheet,
    required this.edge,
    required this.line,
    required this.base,
  });

  final bool on;

  /// Content fills. thin: the iOS fill (tracks, quiet buttons) · regular:
  /// cards, rows, chips, fields · strong: raised thumbs. [sheet]: a sheet's
  /// glass tint, or its solid fill with Glass effects off.
  final Color thin, regular, strong, sheet, edge, line;

  /// The grouped ground every screen sits on.
  final Color base;

  static const light = HisaabGlass(
    on: true,
    thin: Color(0x1F767680), // rgba(118,118,128,.12)
    regular: Color(0xFFFFFFFF),
    strong: Color(0xFFFFFFFF),
    // Grouped ground at 94%: white cards on it still read as cards, and the
    // glass shows at the rim and the lensed edge.
    sheet: Color(0xF0F2F2F7),
    edge: Color(0x2E3C3C43), // rgba(60,60,67,.18)
    line: Color(0x2E3C3C43),
    base: Color(0xFFF2F2F7),
  );

  static const dark = HisaabGlass(
    on: true,
    thin: Color(0x3D767680), // rgba(118,118,128,.24)
    regular: Color(0xFF1C1C1E),
    strong: Color(0xFF1C1C1E),
    sheet: Color(0xF0121214),
    edge: Color(0xFF38383A),
    line: Color(0xFF38383A),
    base: Color(0xFF000000),
  );

  /// Glass effects off: solid controls and sheets; content is unchanged.
  static const solidLight = HisaabGlass(
    on: false,
    thin: Color(0x1F767680),
    regular: Color(0xFFFFFFFF),
    strong: Color(0xFFFFFFFF),
    sheet: Color(0xFFF2F2F7),
    edge: Color(0x2E3C3C43),
    line: Color(0x2E3C3C43),
    base: Color(0xFFF2F2F7),
  );

  static const solidDark = HisaabGlass(
    on: false,
    thin: Color(0x3D767680),
    regular: Color(0xFF1C1C1E),
    strong: Color(0xFF1C1C1E),
    sheet: Color(0xFF121214),
    edge: Color(0xFF38383A),
    line: Color(0xFF38383A),
    base: Color(0xFF000000),
  );

  /// The app bar's scroll-under blur (iOS 27's scroll edge surface): the
  /// design's σ 11 less 25%. Liquid Glass surfaces bring their own.
  ui.ImageFilter get blur => ui.ImageFilter.blur(sigmaX: 8.25, sigmaY: 8.25);

  @override
  HisaabGlass copyWith() => this;

  @override
  HisaabGlass lerp(HisaabGlass? other, double t) => t < .5 || other == null ? this : other;
}

extension HisaabContext on BuildContext {
  ColorScheme get cs => Theme.of(this).colorScheme;
  HisaabColors get hc => Theme.of(this).extension<HisaabColors>()!;
  HisaabGlass get glass => Theme.of(this).extension<HisaabGlass>()!;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

const _tab = [FontFeature.tabularFigures()];

/// Type scale (Inter; IBM Plex Mono marks facts read from an SMS).
abstract final class T {
  static const display = TextStyle(fontSize: 40, height: 48 / 40, fontWeight: FontWeight.w600, letterSpacing: -.6);
  static const hl = TextStyle(fontSize: 24, height: 32 / 24, fontWeight: FontWeight.w600, letterSpacing: -.2);
  static const tl = TextStyle(fontSize: 20, height: 25 / 20, fontWeight: FontWeight.w600, letterSpacing: .3);
  static const t = TextStyle(fontSize: 16, height: 24 / 16, fontWeight: FontWeight.w600);
  static const bl = TextStyle(fontSize: 16, height: 24 / 16, fontWeight: FontWeight.w400);
  static const b = TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w400);
  static const l = TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500);
  static const ls = TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500, letterSpacing: .2);
  static const lsReg = TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w400, letterSpacing: .2);
  static const eyebrow = TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, letterSpacing: .8);

  /// iOS grouped-list section header; set it in capitals.
  static const sec = TextStyle(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w400, letterSpacing: .2);
  static const mono = TextStyle(fontFamily: 'IBMPlexMono', fontSize: 13, height: 20 / 13, fontFeatures: _tab);
  static const monoS = TextStyle(fontFamily: 'IBMPlexMono', fontSize: 12, height: 16 / 12, fontFeatures: _tab);
  static const num = TextStyle(fontFeatures: _tab);
}

// One instance per (brightness, glass): rebuilding the app with the same
// pair hands MaterialApp the identical theme, so nothing animates.
final _themes = <(Brightness, bool), ThemeData>{};

ThemeData hisaabTheme(Brightness b, {bool glass = true}) => _themes[(b, glass)] ??= _theme(b, glass);

ThemeData _theme(Brightness b, bool glassOn) {
  final dark = b == Brightness.dark;
  final h = dark ? HisaabColors.dark : HisaabColors.light;
  final g = switch ((dark, glassOn)) {
    (false, true) => HisaabGlass.light,
    (true, true) => HisaabGlass.dark,
    (false, false) => HisaabGlass.solidLight,
    (true, false) => HisaabGlass.solidDark,
  };
  // iOS system colours (systemBlue, labels, grays, separators).
  final c = dark
      ? const _Base(
          bg: Color(0xFF000000), scLow: Color(0xFF0E0E10), sc: Color(0xFF1C1C1E), scHigh: Color(0xFF2C2C2E),
          scHighest: Color(0xFF3A3A3C), on: Color(0xFFFFFFFF), onVar: Color(0xFFEBEBF5), outline: Color(0xFF8E8E93),
          outlineVar: Color(0xFF38383A), primary: Color(0xFF0A84FF), onPrimary: Color(0xFFFFFFFF),
          primaryC: Color(0xFF0A2A52), onPrimaryC: Color(0xFFB8D8FF), error: Color(0xFFFF453A),
          onError: Color(0xFFFFFFFF), errorC: Color(0xFF4A0D0A), onErrorC: Color(0xFFFFC9C5),
          snack: Color(0xDBF2F2F8), onSnack: Color(0xFF1B1C1F), snackAction: Color(0xFF007AFF),
          scrim: Color(0x2E000000))
      : const _Base(
          bg: Color(0xFFF2F2F7), scLow: Color(0xFFF7F7FA), sc: Color(0xFFEFEFF4), scHigh: Color(0xFFE5E5EA),
          scHighest: Color(0xFFD1D1D6), on: Color(0xFF000000), onVar: Color(0xFF3C3C43), outline: Color(0xFF8E8E93),
          outlineVar: Color(0x2E3C3C43), primary: Color(0xFF007AFF), onPrimary: Color(0xFFFFFFFF),
          primaryC: Color(0xFFE5F0FF), onPrimaryC: Color(0xFF00449E), error: Color(0xFFD70015),
          onError: Color(0xFFFFFFFF), errorC: Color(0xFFFFE5E7), onErrorC: Color(0xFF5C0009),
          snack: Color(0xCC1C1E2A), onSnack: Color(0xFFF2F0EB), snackAction: Color(0xFF0A84FF),
          scrim: Color(0x2E000000));

  final scheme = ColorScheme(
    brightness: b,
    primary: c.primary,
    onPrimary: c.onPrimary,
    primaryContainer: c.primaryC,
    onPrimaryContainer: c.onPrimaryC,
    // M3 tonal button, nav indicator, segmented and filter chips read the
    // secondary container; the design paints them all primary-container.
    secondary: c.primary,
    onSecondary: c.onPrimary,
    secondaryContainer: c.primaryC,
    onSecondaryContainer: c.onPrimaryC,
    tertiary: h.amber,
    onTertiary: h.onAmber,
    tertiaryContainer: h.amberC,
    onTertiaryContainer: h.onAmberC,
    error: c.error,
    onError: c.onError,
    errorContainer: c.errorC,
    onErrorContainer: c.onErrorC,
    surface: c.bg,
    onSurface: c.on,
    onSurfaceVariant: c.onVar,
    surfaceContainerLowest: h.card,
    surfaceContainerLow: c.scLow,
    surfaceContainer: c.sc,
    surfaceContainerHigh: c.scHigh,
    surfaceContainerHighest: c.scHighest,
    outline: c.outline,
    outlineVariant: c.outlineVar,
    inverseSurface: c.snack,
    onInverseSurface: c.onSnack,
    inversePrimary: c.snackAction,
    scrim: c.scrim,
    surfaceTint: Colors.transparent,
  );

  const pill = StadiumBorder();
  // Button/nav styles replace the ambient text style, so they must name the family.
  // iOS: 17 pt semibold in a 50 pt capsule.
  const btnText =
      TextStyle(fontFamily: 'Inter', fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, letterSpacing: -.2);
  const btnSize = Size(50, 50);

  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: g.base,
    canvasColor: c.bg,
    extensions: [h, g],
    // Android's default (predictive back → fade-forwards) runs 450 ms and
    // repaints both glass pages under a full-screen fade every frame. Zoom is
    // 300 ms and animates a one-off snapshot of each page instead.
    // ponytail: costs the back-gesture peek; the gesture itself still pops.
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: ZoomPageTransitionsBuilder()},
    ),
    iconTheme: IconThemeData(color: c.onVar, size: 24),
    dividerTheme: DividerThemeData(color: g.line, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: btnSize,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: pill,
        textStyle: btnText,
        iconSize: 18,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: btnSize,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: pill,
        textStyle: btnText,
        foregroundColor: c.primary,
        backgroundColor: g.thin,
        side: BorderSide.none,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: btnSize,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: pill,
        textStyle: btnText,
        foregroundColor: c.primary,
        iconSize: 18,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.primary,
      foregroundColor: c.onPrimary,
      shape: pill,
      extendedTextStyle: btnText,
      extendedIconLabelSpacing: 10,
      extendedPadding: const EdgeInsets.only(left: 16, right: 20),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.snack,
      contentTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 14, height: 20 / 14, color: c.onSnack),
      actionTextColor: c.snackAction,
      elevation: 0,
      shape: const StadiumBorder(side: BorderSide(color: Color(0x1FFFFFFF))),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      modalBarrierColor: c.scrim,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.primary,
      linearTrackColor: g.thin,
      linearMinHeight: 3,
      borderRadius: BorderRadius.circular(2),
    ),
    timePickerTheme: TimePickerThemeData(backgroundColor: h.sheet),
    dialogTheme: DialogThemeData(backgroundColor: h.sheet),
    // The panel is see-through; GlassMenu paints the glass inside it.
    menuTheme: const MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Colors.transparent),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        shadowColor: WidgetStatePropertyAll(Colors.transparent),
        elevation: WidgetStatePropertyAll(0),
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18)))),
      ),
    ),
  );
}

/// App-wide scrolling: the iOS elastic bounce on every platform, and content
/// that fades out at an edge while more of it lies beyond that edge.
class HisaabScroll extends MaterialScrollBehavior {
  const HisaabScroll();

  // ponytail: not AlwaysScrollable, so content that fits doesn't bounce; it
  // would also steal the drag from a sheet's swipe-to-dismiss.
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: RangeMaintainingScrollPhysics());

  // Replaces Android's stretch. Text fields opt out of this hook themselves.
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) =>
      EdgeFade(direction: details.direction, child: child);
}

/// Fades [child] (a viewport) over [EdgeFade.extent] at each edge with
/// content past it, deepening over the first [EdgeFade.extent] of scroll.
class EdgeFade extends StatefulWidget {
  const EdgeFade({super.key, required this.direction, required this.child});
  final AxisDirection direction;
  final Widget child;

  static const extent = 32.0;

  @override
  State<EdgeFade> createState() => _EdgeFadeState();
}

class _EdgeFadeState extends State<EdgeFade> {
  double _before = 0, _after = 0;

  // Only this scrollable's own notifications (depth 0), not nested ones.
  bool _on(ViewportNotificationMixin n, ScrollMetrics m) {
    if (n.depth != 0) return false;
    final b = (m.extentBefore / EdgeFade.extent).clamp(0.0, 1.0);
    final a = (m.extentAfter / EdgeFade.extent).clamp(0.0, 1.0);
    if (b != _before || a != _after) {
      setState(() {
        _before = b;
        _after = a;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
    // Sent after the first layout and whenever the content resizes.
    onNotification: (n) => _on(n, n.metrics),
    child: NotificationListener<ScrollUpdateNotification>(
      onNotification: (n) => _on(n, n.metrics),
      child: _Fade(widget.direction, _before, _after, child: widget.child),
    ),
  );
}

class _Fade extends SingleChildRenderObjectWidget {
  const _Fade(this.direction, this.before, this.after, {super.child});
  final AxisDirection direction;
  final double before, after;

  @override
  _RenderFade createRenderObject(BuildContext context) => _RenderFade(direction, before, after);

  @override
  void updateRenderObject(BuildContext context, _RenderFade r) => r
    ..direction = direction
    ..before = before
    ..after = after
    ..markNeedsPaint();
}

/// A shader mask that skips its offscreen layer when nothing fades, so
/// content that fits costs nothing.
class _RenderFade extends RenderProxyBox {
  _RenderFade(this.direction, this.before, this.after);
  AxisDirection direction;
  double before, after;

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (before == 0 && after == 0) {
      layer = null;
      context.paintChild(child!, offset);
      return;
    }
    final (begin, end) = switch (direction) {
      AxisDirection.down => (Alignment.topCenter, Alignment.bottomCenter),
      AxisDirection.up => (Alignment.bottomCenter, Alignment.topCenter),
      AxisDirection.right => (Alignment.centerLeft, Alignment.centerRight),
      AxisDirection.left => (Alignment.centerRight, Alignment.centerLeft),
    };
    final len = axisDirectionToAxis(direction) == Axis.vertical ? size.height : size.width;
    final s = len <= 0 ? .5 : math.min(EdgeFade.extent / len, .5);
    const ink = Color(0xFF000000);
    final shader = LinearGradient(
      begin: begin,
      end: end,
      colors: [ink.withValues(alpha: 1 - before), ink, ink, ink.withValues(alpha: 1 - after)],
      stops: [0, s, 1 - s, 1],
    ).createShader(Offset.zero & size);
    layer = (layer as ShaderMaskLayer? ?? ShaderMaskLayer())
      ..shader = shader
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    context.pushLayer(layer!, super.paint, offset);
  }
}

class _Base {
  const _Base({
    required this.bg,
    required this.scLow,
    required this.sc,
    required this.scHigh,
    required this.scHighest,
    required this.on,
    required this.onVar,
    required this.outline,
    required this.outlineVar,
    required this.primary,
    required this.onPrimary,
    required this.primaryC,
    required this.onPrimaryC,
    required this.error,
    required this.onError,
    required this.errorC,
    required this.onErrorC,
    required this.snack,
    required this.onSnack,
    required this.snackAction,
    required this.scrim,
  });

  final Color bg, scLow, sc, scHigh, scHighest, on, onVar, outline, outlineVar;
  final Color primary, onPrimary, primaryC, onPrimaryC, error, onError, errorC, onErrorC;
  final Color snack, onSnack, snackAction, scrim;
}
