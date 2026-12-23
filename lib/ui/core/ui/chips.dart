// Chips: categories, tags, filters.

import 'package:flutter/material.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/dashed.dart';
import 'package:tracker/ui/core/ui/money.dart';

enum ChipKind { plain, sugg, sel, add, tag, tagSel }

/// 36 dp outlined pill: a category (with its dot), a tag, an account, or
/// "+ add". Picked = solid ink. [why]: a faint hint after the label ("3×").
class HChip extends StatelessWidget {
  const HChip(this.label, {super.key, this.cat, this.icon, this.why, this.kind = ChipKind.plain, this.onTap});

  final String label;
  final Cat? cat;
  final IconData? icon;
  final String? why;
  final ChipKind kind;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final on = kind == ChipKind.sel || kind == ChipKind.tagSel;
    final add = kind == ChipKind.add;
    final fg = on ? hc.bg : (add ? hc.accent : hc.ink);
    final border = on ? hc.ink : (kind == ChipKind.sugg ? hc.accent : hc.line);
    Widget chip = Material(
      color: on ? hc.ink : Colors.transparent,
      shape: StadiumBorder(side: add ? BorderSide.none : BorderSide(color: border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 36,
          child: Padding(
            padding: EdgeInsets.only(left: add ? 12 : 14, right: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                if (cat != null) Dot(cat!.of(context)),
                if (add && icon != null) Icon(icon, size: 16, color: fg),
                Text(
                  label,
                  style: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: fg),
                ),
                if (why != null && why!.isNotEmpty)
                  Text(
                    why!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: on ? hc.bg.withValues(alpha: .7) : hc.faint,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (add) chip = Dashed(color: hc.accent.withValues(alpha: .6), radius: 18, child: chip);
    return Semantics(selected: on, button: true, child: chip);
  }
}

/// A filter pill with a chevron; picked = accent-tinted.
class FChip extends StatelessWidget {
  const FChip(this.label, {super.key, this.on = false, this.leading, this.onTap});

  final String label;
  final bool on;
  final IconData? leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final fg = on ? hc.accent : hc.ink;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? hc.accentSoft : hc.card,
        shape: StadiumBorder(side: on ? BorderSide.none : BorderSide(color: hc.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 36,
            padding: EdgeInsets.only(left: leading == null ? 12 : 10, right: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                if (leading != null) Icon(leading, size: 16, color: fg),
                Text(
                  label,
                  style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: fg),
                ),
                Icon(Icons.expand_more_rounded, size: 16, color: fg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Chips side by side, wrapping onto the next line.
class ChipWrap extends StatelessWidget {
  const ChipWrap(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: children);
}
