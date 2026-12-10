// Amounts, dots, tracks and badges.

import 'package:flutter/material.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/utils/format.dart';

/// xl: the Entry screen's amount. ml: Home's Expense and Income cards.
enum AmtSize { xl, ml }

/// Symbol / whole units / paise spans with tabular figures; the paise are faint.
class AmountText extends StatelessWidget {
  const AmountText(this.paise, {super.key, required this.size, this.color});

  final int paise;
  final AmtSize size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final (i, d) = money(paise);
    final (fs, dec, h, ls, w) = switch (size) {
      AmtSize.xl => (44.0, 28.0, 50.0, -1.6, FontWeight.w400),
      AmtSize.ml => (22.0, 15.0, 28.0, -.4, FontWeight.w500),
    };
    return Text.rich(
      TextSpan(
        style: T.num.copyWith(fontSize: fs, height: h / fs, letterSpacing: ls, fontWeight: w, color: color ?? hc.ink),
        children: [
          TextSpan(text: '${currency.symbol}$i'),
          TextSpan(
            text: d,
            style: TextStyle(fontSize: dec, color: hc.faint),
          ),
        ],
      ),
      softWrap: false,
    );
  }
}

/// A coloured 8 dp dot: a category, money in, or "not sorted yet".
class Dot extends StatelessWidget {
  const Dot(this.color, {super.key, this.size = 8, this.square = false});
  final Color color;
  final double size;
  final bool square;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(square ? 2 : size / 2)),
  );
}

/// A filled share of a thin track.
class Track extends StatelessWidget {
  const Track(this.share, {super.key, this.color, this.height = 4});
  final double share;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(color: context.hc.fill, borderRadius: BorderRadius.circular(height / 2)),
    child: FractionallySizedBox(
      widthFactor: share.isNaN ? 0 : share.clamp(0, 1),
      child: Container(
        decoration: BoxDecoration(color: color ?? context.hc.ink, borderRadius: BorderRadius.circular(height / 2)),
      ),
    ),
  );
}

/// done: settled. dup: needs you. sms: a fact read from an SMS.
enum Tone { done, dup, sms }

/// A small pill: a word, never colour alone.
class HBadge extends StatelessWidget {
  const HBadge(this.label, {super.key, this.tone = Tone.done});

  final String label;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final (bg, fg) = tone == Tone.dup ? (hc.warn, hc.onWarn) : (hc.fill, hc.muted);
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(
        label,
        style: tone == Tone.sms
            ? T.monoS.copyWith(fontWeight: FontWeight.w500, color: fg)
            : TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}
