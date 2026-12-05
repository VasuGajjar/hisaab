import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Lite tokens: one ground, one ink, one accent. Colour only where it carries
/// data: category dots, chart segments, red for spend going up (and deleting),
/// green for money in and spend going down.
class HisaabColors extends ThemeExtension<HisaabColors> {
  const HisaabColors({
    required this.bg,
    required this.card,
    required this.ink,
    required this.muted,
    required this.faint,
    required this.line,
    required this.fill,
    required this.accent,
    required this.accentSoft,
    required this.up,
    required this.down,
    required this.warn,
    required this.onWarn,
    required this.mark,
  });

  /// [bg] the ground, [card] raised surfaces, [fill] tracks and quiet
  /// buttons, [line] hairlines. [accent] marks "now": today's bar, the typed
  /// amount, links. [warn]/[onWarn]: the "needs you" pill. [mark]: facts
  /// highlighted in a raw SMS.
  final Color bg, card, ink, muted, faint, line, fill, accent, accentSoft, up, down, warn, onWarn, mark;

  static const light = HisaabColors(
    bg: Color(0xFFFAFAFA),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF111114),
    muted: Color(0xFF6B6B72),
    faint: Color(0xFFA9A9B0),
    line: Color(0xFFECECEF),
    fill: Color(0xFFF2F2F4),
    accent: Color(0xFF4447D6),
    accentSoft: Color(0xFFECECFC),
    up: Color(0xFFB3261E),
    down: Color(0xFF1E7A3C),
    warn: Color(0xFFFFF1E2),
    onWarn: Color(0xFF8A4300),
    mark: Color(0x294447D6),
  );

  static const dark = HisaabColors(
    bg: Color(0xFF0E0E10),
    card: Color(0xFF17171A),
    ink: Color(0xFFF2F2F4),
    muted: Color(0xFF9C9CA4),
    faint: Color(0xFF6E6E76),
    line: Color(0xFF26262B),
    fill: Color(0xFF1F1F23),
    accent: Color(0xFFA9ABFF),
    accentSoft: Color(0xFF25264A),
    up: Color(0xFFFF8A80),
    down: Color(0xFF7DD69A),
    warn: Color(0xFF3A2614),
    onWarn: Color(0xFFFFC48A),
    mark: Color(0x29A9ABFF),
  );

  // ponytail: nothing overrides or animates these tokens, so copyWith/lerp stay trivial.
  @override
  HisaabColors copyWith() => this;

  @override
  HisaabColors lerp(HisaabColors? other, double t) => t < .5 || other == null ? this : other;
}

extension HisaabContext on BuildContext {
  ColorScheme get cs => Theme.of(this).colorScheme;
  HisaabColors get hc => Theme.of(this).extension<HisaabColors>()!;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

const _tab = [FontFeature.tabularFigures()];

/// Type scale (Inter; IBM Plex Mono for what was read from an SMS).
abstract final class T {
  static const hl = TextStyle(fontSize: 24, height: 32 / 24, fontWeight: FontWeight.w600, letterSpacing: -.4);
  static const tl = TextStyle(fontSize: 20, height: 26 / 20, fontWeight: FontWeight.w600, letterSpacing: -.3);

  /// Screen and sheet titles.
  static const h = TextStyle(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w600, letterSpacing: -.2);
  static const t = TextStyle(fontSize: 16, height: 24 / 16, fontWeight: FontWeight.w600);
  static const bl = TextStyle(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w400);
  static const b = TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w400);
  static const l = TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500);
  static const s = TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w400);

  /// Small capitals over a group: set it in capitals.
  static const cap = TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500, letterSpacing: .6);
  static const monoS = TextStyle(fontFamily: 'IBMPlexMono', fontSize: 12, height: 16 / 12, fontFeatures: _tab);
  static const num = TextStyle(fontFeatures: _tab);
}

// One instance per brightness: rebuilding the app hands MaterialApp the
// identical theme, so nothing animates.
final _themes = <Brightness, ThemeData>{};

ThemeData hisaabTheme(Brightness b) => _themes[b] ??= _theme(b);

ThemeData _theme(Brightness b) {
  final dark = b == Brightness.dark;
  final h = dark ? HisaabColors.dark : HisaabColors.light;

  final scheme = ColorScheme(
    brightness: b,
    primary: h.accent,
    onPrimary: dark ? h.bg : Colors.white,
    primaryContainer: h.accentSoft,
    onPrimaryContainer: h.accent,
    secondary: h.accent,
    onSecondary: dark ? h.bg : Colors.white,
    secondaryContainer: h.accentSoft,
    onSecondaryContainer: h.accent,
    tertiary: h.onWarn,
    onTertiary: h.warn,
    tertiaryContainer: h.warn,
    onTertiaryContainer: h.onWarn,
    error: h.up,
    onError: dark ? h.bg : Colors.white,
    errorContainer: h.warn,
    onErrorContainer: h.up,
    surface: h.bg,
    onSurface: h.ink,
    onSurfaceVariant: h.muted,
    surfaceContainerLowest: h.card,
    surfaceContainerLow: h.card,
    surfaceContainer: h.card,
    surfaceContainerHigh: h.card,
    surfaceContainerHighest: h.fill,
    outline: h.faint,
    outlineVariant: h.line,
    inverseSurface: h.ink,
    onInverseSurface: h.bg,
    inversePrimary: dark ? HisaabColors.light.accent : HisaabColors.dark.accent,
    scrim: const Color(0x47000000),
    surfaceTint: Colors.transparent,
  );

  const pill = StadiumBorder();
  // Button styles replace the ambient text style, so they name the family.
  const btnText = TextStyle(fontFamily: 'Inter', fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600);
  const btnSize = Size(52, 52);

  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: h.bg,
    canvasColor: h.bg,
    extensions: [h],
    pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: ZoomPageTransitionsBuilder()}),
    iconTheme: IconThemeData(color: h.ink, size: 22),
    dividerTheme: DividerThemeData(color: h.line, thickness: 1, space: 1),
    // The CTA: an ink pill. Text buttons and links are the accent.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: btnSize,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: pill,
        textStyle: btnText,
        iconSize: 18,
        backgroundColor: h.ink,
        foregroundColor: h.bg,
        disabledBackgroundColor: h.fill,
        disabledForegroundColor: h.faint,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: btnSize,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: pill,
        textStyle: btnText,
        foregroundColor: h.ink,
        backgroundColor: h.fill,
        side: BorderSide.none,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: pill,
        textStyle: btnText.copyWith(fontSize: 15),
        foregroundColor: h.accent,
        iconSize: 18,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      contentTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 14, height: 20 / 14, color: h.bg),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      modalBarrierColor: Color(0x47000000),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: h.ink,
      linearTrackColor: h.fill,
      linearMinHeight: 2,
      borderRadius: BorderRadius.circular(1),
    ),
    // Only the hint colour: a themed border would also draw inside
    // the collapsed fields the screens frame themselves.
    inputDecorationTheme: InputDecorationTheme(hintStyle: TextStyle(color: h.faint)),
    timePickerTheme: TimePickerThemeData(backgroundColor: h.bg),
    datePickerTheme: DatePickerThemeData(backgroundColor: h.bg, headerBackgroundColor: h.bg),
    dialogTheme: DialogThemeData(
      backgroundColor: h.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
  );
}

/// App-wide scrolling: the elastic bounce on every platform, and content
/// that fades out at an edge while more of it lies beyond that edge.
class HisaabScroll extends MaterialScrollBehavior {
  const HisaabScroll();

  // ponytail: not AlwaysScrollable, so content that fits doesn't bounce; it
  // would also steal the drag from a sheet's swipe-to-dismiss.
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: RangeMaintainingScrollPhysics());

  // Replaces Android's stretch. Vertical lists only: sideways chip and tab
  // rows show their cut-off edge as is. Text fields opt out of this hook.
  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) =>
      axisDirectionToAxis(details.direction) == Axis.vertical
      ? EdgeFade(direction: details.direction, child: child)
      : child;

  // No scrollbars: the edge fade says there is more.
  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) => child;
}

/// Fades [child] (a viewport) over [EdgeFade.extent] at each edge with
/// content past it, deepening over the first [EdgeFade.extent] of scroll.
class EdgeFade extends StatefulWidget {
  const EdgeFade({super.key, required this.direction, required this.child});
  final AxisDirection direction;
  final Widget child;

  static const extent = 24.0;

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
      colors: [
        ink.withValues(alpha: 1 - before),
        ink,
        ink,
        ink.withValues(alpha: 1 - after),
      ],
      stops: [0, s, 1 - s, 1],
    ).createShader(Offset.zero & size);
    layer = (layer as ShaderMaskLayer? ?? ShaderMaskLayer())
      ..shader = shader
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    context.pushLayer(layer!, super.paint, offset);
  }
}
