// Buttons and tap targets.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:tracker/ui/core/themes/theme.dart';

enum IBtnKind { plain, solid }

/// A round 44 dp icon button: plain, or solid ink (the add button).
class IBtn extends StatelessWidget {
  const IBtn({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.kind = IBtnKind.plain,
    this.size = 44,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final IBtnKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, solid = kind == IBtnKind.solid;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: solid ? 26 : 22),
      style: IconButton.styleFrom(
        foregroundColor: solid ? hc.bg : hc.ink,
        backgroundColor: solid ? hc.ink : null,
        fixedSize: Size.square(size),
        minimumSize: Size.square(size),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

/// Back arrow for a pushed page.
class BackBtn extends StatelessWidget {
  const BackBtn({super.key, this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IBtn(
    icon: Icons.chevron_left_rounded,
    tooltip: 'Back',
    onPressed: onPressed ?? () => Navigator.maybePop(context),
  );
}

/// A text action in a bar: Save, Add, Clear all. Faint when [onPressed] is null.
class BarAction extends StatelessWidget {
  const BarAction(this.label, {super.key, this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(disabledForegroundColor: context.hc.faint),
    child: Text(label),
  );
}

/// A tap target whose pressed highlight is a rounded box reaching [bleed]
/// past [child]'s sides, so the ink doesn't hug the content; the layout and
/// the tappable area stay [child]'s own.
class Pressable extends StatelessWidget {
  const Pressable({super.key, required this.onTap, required this.child, this.bleed = 12});
  final VoidCallback? onTap;
  final Widget child;
  final double bleed;

  @override
  Widget build(BuildContext context) => _Bleed(
    bleed,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: bleed),
        child: child,
      ),
    ),
  );
}

/// Lays [child] out [by] wider on each side, centred, but takes only the
/// narrower size itself: the overhang paints, and isn't hit-tested.
class _Bleed extends SingleChildRenderObjectWidget {
  const _Bleed(this.by, {super.child});
  final double by;

  @override
  _RenderBleed createRenderObject(BuildContext context) => _RenderBleed(by);

  @override
  void updateRenderObject(BuildContext context, _RenderBleed r) => r
    ..by = by
    ..markNeedsLayout();
}

class _RenderBleed extends RenderShiftedBox {
  _RenderBleed(this.by) : super(null);
  double by;

  @override
  void performLayout() {
    final c = constraints, kid = child!;
    kid.layout(c.copyWith(minWidth: c.minWidth + 2 * by, maxWidth: c.maxWidth + 2 * by), parentUsesSize: true);
    size = c.constrain(Size(kid.size.width - 2 * by, kid.size.height));
    (kid.parentData! as BoxParentData).offset = Offset(-by, 0);
  }
}

/// A text action inside a row: Delete, Forget, Remove.
class RowAction extends StatelessWidget {
  const RowAction(this.label, this.onTap, {super.key, this.semanticLabel, this.danger = true});
  final String label;
  final VoidCallback onTap;
  final String? semanticLabel;
  final bool danger;

  @override
  // Its own node: inside a tappable row it would merge into the row's label.
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: semanticLabel,
    excludeSemantics: semanticLabel != null,
    button: true,
    onTap: semanticLabel == null ? null : onTap,
    child: TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: danger ? context.hc.up : context.hc.accent,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600),
      ),
      child: Text(label),
    ),
  );
}

/// A quiet text action, left-aligned: Not an expense, Delete this payment.
class TextLink extends StatelessWidget {
  const TextLink(this.label, this.onTap, {super.key, this.color});
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: color ?? context.hc.muted,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w500),
      ),
      child: Text(label),
    ),
  );
}
