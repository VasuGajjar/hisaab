import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'data.dart';
import 'format.dart';
import 'theme.dart';

// ---------------------------------------------------------------------------
// Painters

/// A 1 dp dashed outline round a rounded rect (Flutter has no dashed border).
class Dashed extends StatelessWidget {
  const Dashed({super.key, required this.child, required this.color, required this.radius});

  final Widget child;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) => CustomPaint(foregroundPainter: _DashPainter(color, radius), child: child);
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color, this.radius);

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(.5);
    final path = Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(math.min(radius, r.shortestSide / 2))));
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke;
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, d + 4), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter o) => o.color != color || o.radius != radius;
}

/// A dashed horizontal line: chart averages.
class _HDashPainter extends CustomPainter {
  _HDashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, 0), Offset(math.min(x + 3, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(_HDashPainter o) => o.color != color;
}

// ---------------------------------------------------------------------------
// Page

/// The ground every screen sits on.
class Ambient extends StatelessWidget {
  const Ambient({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(color: context.hc.bg, child: child);
}

/// A screen: a 56 dp bar, then the body. No glass, no scroll-under effects.
class LitePage extends StatelessWidget {
  const LitePage({super.key, required this.bar, required this.body, this.fab});
  final Widget bar, body;
  final Widget? fab;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.hc.bg,
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          bar,
          Expanded(child: body),
        ],
      ),
    ),
    floatingActionButton: fab,
  );
}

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

/// The 56 dp bar: a leading button, the title, trailing actions.
/// [center]: the title centred between them (the add and edit screen).
class NavBar extends StatelessWidget {
  const NavBar({super.key, required this.title, this.leading, this.actions = const [], this.center = false});

  final String title;
  final Widget? leading;
  final List<Widget> actions;
  final bool center;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 56,
    child: Padding(
      padding: EdgeInsets.only(left: leading == null ? 24 : 12, right: 12),
      child: Row(
        spacing: 4,
        children: [
          ?leading,
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: center ? TextAlign.center : TextAlign.start,
                style: T.h,
              ),
            ),
          ),
          ...actions,
        ],
      ),
    ),
  );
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

// ---------------------------------------------------------------------------
// Controls

/// The Lite switch: a 44 × 26 track, ink when on. The 48 dp box around it
/// toggles it too.
class HSwitch extends StatelessWidget {
  const HSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, dark = context.isDark;
    final knob = dark ? (value ? hc.bg : const Color(0xFFE9E9EC)) : Colors.white;
    return Semantics(
      toggled: value,
      enabled: onChanged != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: SizedBox(
          width: 52,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 44,
              height: 26,
              padding: const EdgeInsets.all(3),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              decoration: BoxDecoration(
                color: value ? hc.ink : (dark ? hc.line : const Color(0xFFE4E4E8)),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: knob,
                  shape: BoxShape.circle,
                  boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, 1))],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How long a tab switch takes: Seg's thumb slide, and the content it swaps.
const tabSwitch = Duration(milliseconds: 240);

/// Two or more options on a grey pill track; a raised thumb slides to the
/// picked one.
class Seg<V> extends StatelessWidget {
  const Seg({super.key, required this.value, required this.options, required this.onChanged, this.label});

  final V value;
  final List<(V, String, IconData?)> options;
  final ValueChanged<V> onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final n = options.length, i = options.indexWhere((o) => o.$1 == value);
    return Semantics(
      label: label,
      container: true,
      child: Container(
        height: 44,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: hc.fill, borderRadius: BorderRadius.circular(22)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (i >= 0)
              AnimatedAlign(
                duration: tabSwitch,
                curve: Curves.easeOutCubic,
                alignment: Alignment(n == 1 ? 0 : -1 + 2 * i / (n - 1), 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / n,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.isDark ? hc.line : hc.card,
                      borderRadius: BorderRadius.circular(19),
                      boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 3, offset: Offset(0, 1))],
                    ),
                  ),
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (v, text, icon) in options)
                  Expanded(
                    child: Semantics(
                      selected: v == value,
                      button: true,
                      child: Material(
                        type: MaterialType.transparency,
                        shape: const StadiumBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => onChanged(v),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: 6,
                              children: [
                                if (icon != null) Icon(icon, size: 16, color: v == value ? hc.ink : hc.muted),
                                Flexible(
                                  child: Text(
                                    text,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15,
                                      height: 20 / 15,
                                      fontWeight: v == value ? FontWeight.w600 : FontWeight.w500,
                                      color: v == value ? hc.ink : hc.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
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

/// Text tabs over a hairline; the picked one is ink with an underline.
class TextTabs extends StatelessWidget {
  const TextTabs({super.key, required this.tabs, required this.index, required this.onTap});
  final List<String> tabs;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: hc.line)),
      ),
      child: Row(
        spacing: 24,
        children: [
          for (final (i, label) in tabs.indexed)
            Semantics(
              selected: i == index,
              button: true,
              excludeSemantics: true,
              label: label,
              child: Pressable(
                onTap: () => onTap(i),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: 42,
                      child: Center(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: i == index ? FontWeight.w600 : FontWeight.w500,
                            color: i == index ? hc.ink : hc.muted,
                          ),
                        ),
                      ),
                    ),
                    AnimatedContainer(
                      duration: tabSwitch,
                      height: 2,
                      width: 40,
                      constraints: const BoxConstraints(minWidth: 24),
                      decoration: BoxDecoration(
                        color: i == index ? hc.ink : Colors.transparent,
                        borderRadius: BorderRadius.circular(1),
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
}

/// Swaps [child] when [index] changes: the new one slides in from the side
/// of the tab picked (higher index: from the right) as the old one fades out
/// the other way, and the height follows.
class TabSwitch extends StatefulWidget {
  const TabSwitch({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  State<TabSwitch> createState() => _TabSwitchState();
}

class _TabSwitchState extends State<TabSwitch> {
  double _dir = 1;

  @override
  void didUpdateWidget(TabSwitch old) {
    super.didUpdateWidget(old);
    if (widget.index != old.index) _dir = widget.index > old.index ? 1 : -1;
  }

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: tabSwitch,
    curve: Curves.easeOutCubic,
    alignment: Alignment.topCenter,
    child: AnimatedSwitcher(
      duration: tabSwitch,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
      // A new closure each build, so AnimatedSwitcher re-wraps every child on
      // a switch: the one leaving gets the new direction too, and exits away.
      transitionBuilder: (c, a) {
        final dx = c.key == ValueKey(widget.index) ? .08 * _dir : -.08 * _dir;
        return FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(begin: Offset(dx, 0), end: Offset.zero).animate(a),
            child: c,
          ),
        );
      },
      child: KeyedSubtree(key: ValueKey(widget.index), child: widget.child),
    ),
  );
}

// ---------------------------------------------------------------------------
// Money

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

// ---------------------------------------------------------------------------
// Badges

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

// ---------------------------------------------------------------------------
// Transaction row

/// The colour a payment's dot takes: its category, green for money in,
/// faint while it waits on you or isn't counted.
Color txnColor(BuildContext context, Txn t) => switch (t.status) {
  TxnStatus.filed => (t.splits.isEmpty ? t.cat : t.splits.first.$1)?.of(context) ?? context.hc.faint,
  TxnStatus.credit => context.hc.down,
  _ => context.hc.faint,
};

/// What a payment is, in a word or two: "Food", "Needs a category", "Refund".
String txnKind(Txn t) => switch (t.status) {
  TxnStatus.needs => 'Needs a category',
  TxnStatus.dup => 'Duplicate?',
  TxnStatus.unread => "Couldn't read",
  TxnStatus.ignored => t.own ? 'Own account' : 'Not counted',
  TxnStatus.credit =>
    t.refundOf != null
        ? 'Refund'
        : switch (t.creditKind) {
            'income' => 'Income',
            'moneyBack' => 'Money back',
            'refund' => 'Refund',
            _ => 'Money in',
          },
  TxnStatus.filed =>
    t.cat == null ? 'Filed' : (t.splits.length < 2 ? t.cat!.short : '${t.cat!.short} +${t.splits.length - 1}'),
};

/// Whether a payment is waiting on you.
bool txnWaits(Txn t) => t.status == TxnStatus.needs || t.status == TxnStatus.dup || t.status == TxnStatus.unread;

/// One payment: dot, payee, what · when · where, amount. [dated]: the day,
/// not just the time. [detail]: tags and the note too.
class TxnTile extends StatelessWidget {
  const TxnTile(this.t, {super.key, this.dated = false, this.detail = false, this.onTap});

  final Txn t;
  final bool dated, detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final ignored = t.status == TxnStatus.ignored;
    final when = dated ? dowDayMon(t.when) : time12(t.when);
    final rest = [
      when,
      if (t.acct.isNotEmpty) t.acct,
      if (t.reimb) 'reimbursable',
      if (detail) ...t.tags.map((g) => '#$g'),
      if (detail && t.note.isNotEmpty) '“${t.note}”',
    ];
    return Pressable(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            spacing: 12,
            children: [
              Dot(txnColor(context, t)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 1,
                  children: [
                    Text(
                      t.name.isEmpty ? 'Unknown payee' : t.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        height: 20 / 15,
                        fontWeight: FontWeight.w500,
                        color: ignored ? hc.muted : hc.ink,
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: txnKind(t),
                            style: txnWaits(t) ? TextStyle(color: hc.onWarn, fontWeight: FontWeight.w500) : null,
                          ),
                          TextSpan(text: ' · ${rest.join(' · ')}'),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.s.copyWith(color: hc.muted),
                    ),
                  ],
                ),
              ),
              Text(
                '${t.inflow && t.status != TxnStatus.unread ? '+' : ''}${rupees(t.paise)}',
                style: T.num.copyWith(
                  fontSize: 15,
                  height: 20 / 15,
                  fontWeight: FontWeight.w500,
                  color: ignored ? hc.faint : (t.inflow && t.status == TxnStatus.credit ? hc.down : hc.ink),
                  decoration: ignored ? TextDecoration.lineThrough : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A day's heading over its payments: "Today", and its total.
class DayHeader extends StatelessWidget {
  const DayHeader(this.left, this.right, {super.key});
  final String left, right;

  @override
  Widget build(BuildContext context) {
    final muted = context.hc.muted;
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Text(
              left,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.s.copyWith(color: muted),
            ),
          ),
          Text(right, style: T.monoS.copyWith(color: muted)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Chips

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

/// "View as" tabs: icon + word, the picked one solid ink.
class VTabs<V> extends StatelessWidget {
  const VTabs({super.key, required this.value, required this.options, required this.onChanged});
  final V value;
  final List<(V, String, IconData)> options;
  final ValueChanged<V> onChanged;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        children: [
          for (final (v, label, icon) in options)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Semantics(
                selected: v == value,
                button: true,
                child: Material(
                  color: v == value ? hc.ink : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onChanged(v),
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          Icon(icon, size: 16, color: v == value ? hc.bg : hc.muted),
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: v == value ? FontWeight.w600 : FontWeight.w500,
                              color: v == value ? hc.bg : hc.muted,
                            ),
                          ),
                        ],
                      ),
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

// ---------------------------------------------------------------------------
// What the SMS said: a dashed card, mono text, the facts marked

class Receipt extends StatelessWidget {
  const Receipt({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return Dashed(
      color: context.isDark ? hc.faint.withValues(alpha: .5) : const Color(0xFFD6D6DC),
      radius: 18,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: hc.card, borderRadius: BorderRadius.circular(18)),
        child: DefaultTextStyle.merge(
          style: T.monoS.copyWith(height: 19 / 12, color: hc.muted),
          child: IconTheme.merge(
            data: IconThemeData(color: hc.muted, size: 18),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The SMS card's top line: sender · when, and something on the right.
class ReceiptHead extends StatelessWidget {
  const ReceiptHead(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 24),
    child: Row(
      spacing: 6,
      children: [
        const Icon(Icons.sms_outlined, size: 18),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.s.copyWith(color: context.hc.muted),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Raw SMS text; [brackets] become marked facts.
class RawSms extends StatelessWidget {
  const RawSms(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final spans = <TextSpan>[];
    text.splitMapJoin(
      RegExp(r'\[([^\]]*)\]'),
      onMatch: (m) {
        spans.add(
          TextSpan(
            text: m[1],
            style: TextStyle(backgroundColor: hc.mark, color: hc.ink),
          ),
        );
        return '';
      },
      onNonMatch: (s) {
        spans.add(TextSpan(text: s));
        return '';
      },
    );
    return Text.rich(
      TextSpan(children: spans),
      style: T.monoS.copyWith(height: 19 / 12, color: hc.muted),
    );
  }
}

/// Label | value pairs read from an SMS.
class Facts extends StatelessWidget {
  const Facts(this.rows, {super.key});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return Column(
      spacing: 4,
      children: [
        for (final (k, v) in rows)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              SizedBox(
                width: 64,
                child: Text(
                  k,
                  style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: hc.muted),
                ),
              ),
              Expanded(
                child: Text(
                  v,
                  style: T.monoS.copyWith(fontSize: 12.5, height: 18 / 12.5, color: hc.ink),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Fields

/// A small capital label over a field or chip group.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.trailing});
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(text.toUpperCase(), style: T.cap.copyWith(color: context.hc.muted)),
      ),
      if (trailing != null) Text(trailing!, style: T.s.copyWith(color: context.hc.faint)),
    ],
  );
}

/// An outlined 48 dp text field, its label above it.
class InkField extends StatefulWidget {
  const InkField({super.key, this.label, this.hint, this.initial, this.onChanged});

  final String? label, hint, initial;
  final ValueChanged<String>? onChanged;

  @override
  State<InkField> createState() => _InkFieldState();
}

class _InkFieldState extends State<InkField> {
  late final _c = TextEditingController(text: widget.initial);
  final _f = FocusNode();

  @override
  void initState() {
    super.initState();
    _f.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (widget.label != null) FieldLabel(widget.label!),
        GestureDetector(
          onTap: _f.requestFocus,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: hc.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _f.hasFocus ? hc.ink : hc.line),
            ),
            alignment: Alignment.centerLeft,
            child: TextField(
              controller: _c,
              focusNode: _f,
              onChanged: widget.onChanged,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration.collapsed(
                hintText: widget.hint ?? widget.label,
                hintStyle: TextStyle(color: hc.faint),
              ),
              style: TextStyle(fontSize: 15, height: 20 / 15, color: hc.ink),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Containers & rows

enum BannerTone { warn, err, info, ok }

/// A note on a card: an icon in its tone, a title, text, text actions.
class HBanner extends StatelessWidget {
  const HBanner({
    super.key,
    required this.icon,
    required this.title,
    this.text,
    this.tone = BannerTone.info,
    this.actions = const [],
  });

  final IconData icon;
  final String title;
  final String? text;
  final BannerTone tone;
  final List<(String, VoidCallback)> actions;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final (bg, fg, ink) = switch (tone) {
      BannerTone.warn => (hc.warn, hc.onWarn, hc.onWarn),
      BannerTone.err => (hc.warn, hc.up, hc.ink),
      BannerTone.info => (hc.card, hc.accent, hc.ink),
      BannerTone.ok => (hc.card, hc.down, hc.ink),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Icon(icon, size: 20, color: fg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  title,
                  style: T.b.copyWith(fontWeight: FontWeight.w600, color: ink),
                ),
                if (text != null) Text(text!, style: T.b.copyWith(color: tone == BannerTone.warn ? ink : hc.muted)),
                if (actions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 4,
                        children: [
                          for (final (label, onTap) in actions)
                            TextButton(
                              onPressed: onTap,
                              style: TextButton.styleFrom(
                                foregroundColor: tone == BannerTone.warn ? ink : hc.accent,
                                minimumSize: const Size(0, 40),
                              ),
                              child: Text(label),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A group of rows on one card.
class HCard extends StatelessWidget {
  const HCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(color: context.hc.card, borderRadius: BorderRadius.circular(18)),
    child: Material(type: MaterialType.transparency, child: child),
  );
}

/// The chevron that ends a row that opens something.
class Chevron extends StatelessWidget {
  const Chevron({super.key});

  @override
  Widget build(BuildContext context) => Icon(Icons.chevron_right_rounded, size: 20, color: context.hc.faint);
}

const chevron = Chevron();

/// A list row: title, an optional line under it, something at the end.
class Li extends StatelessWidget {
  const Li({
    super.key,
    required this.title,
    this.icon,
    this.leading,
    this.sub,
    this.subMono = false,
    this.note,
    this.value,
    this.trailing,
    this.onTap,
    this.titleStyle,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  });

  final String title;
  final IconData? icon;
  final Widget? leading;

  /// [sub] under the title, then [note]; [value] faint at the end, before [trailing].
  final String? sub, note, value;
  final bool subMono;
  final Widget? trailing;
  final VoidCallback? onTap;
  final TextStyle? titleStyle;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: padding,
          child: Row(
            spacing: 12,
            children: [
              if (icon != null) Icon(icon, size: 20, color: hc.muted),
              ?leading,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 1,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 15, height: 20 / 15, color: hc.ink).merge(titleStyle),
                    ),
                    if (sub != null)
                      Text(
                        sub!,
                        style: subMono ? T.monoS.copyWith(color: hc.muted) : T.s.copyWith(color: hc.muted),
                      ),
                    if (note != null) Text(note!, style: T.s.copyWith(color: hc.muted)),
                  ],
                ),
              ),
              if (value != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 136),
                  child: Text(
                    value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: T.s.copyWith(color: hc.faint),
                  ),
                ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// A hairline between rows of a group.
class LiDivider extends StatelessWidget {
  const LiDivider({super.key});

  @override
  Widget build(BuildContext context) => const Divider(indent: 16, endIndent: 16);
}

/// A row with a switch at the end; the row toggles it too.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    required this.sub,
    required this.value,
    required this.onChanged,
    this.onTap,
  });

  final String title, sub;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// A tap on the row's text, when it does something else (pick a time).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Li(
      title: title,
      sub: sub,
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      onTap: onTap ?? () => onChanged(!value),
      trailing: HSwitch(value: value, onChanged: onChanged),
    ),
  );
}

/// Small grey capitals.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(), style: T.cap.copyWith(color: context.hc.muted));
}

/// A group's heading: small grey capitals.
class SecLabel extends StatelessWidget {
  const SecLabel(this.text, {super.key, this.top = 20, this.side = 4});
  final String text;
  final double top, side;

  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.fromLTRB(side, top, side, 8), child: Eyebrow(text));
}

/// A muted line of help under or over a group.
class Note extends StatelessWidget {
  const Note(this.text, {super.key, this.padding = const EdgeInsets.fromLTRB(4, 4, 4, 8), this.faint = false});
  final String text;
  final EdgeInsets padding;
  final bool faint;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Text(text, style: T.s.copyWith(color: faint ? context.hc.faint : context.hc.muted)),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, required this.text, this.action});
  final String title, text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 8),
    child: Column(
      spacing: 8,
      children: [
        Text(title, textAlign: TextAlign.center, style: T.t),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: T.b.copyWith(color: context.hc.muted),
          ),
        ),
        if (action != null) Padding(padding: const EdgeInsets.only(top: 8), child: action),
      ],
    ),
  );
}

/// A round ink mark: done.
class Seal extends StatelessWidget {
  const Seal({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 48,
    decoration: BoxDecoration(color: context.hc.ink, shape: BoxShape.circle),
    child: Icon(Icons.check_rounded, color: context.hc.bg),
  );
}

/// Onboarding's five step dashes.
class Steps extends StatelessWidget {
  const Steps(this.at, {super.key});
  final int at;
  static const of = 5;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Step ${at + 1} of $of',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        for (var i = 0; i < of; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: i == at ? 28 : 16,
            height: 4,
            decoration: BoxDecoration(
              color: i == at ? context.hc.ink : context.hc.line,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Charts. Every chart carries its numbers as text.

/// "1.2k", "450", "".
String kShort(int paise) {
  final r = paise / 100;
  if (r <= 0) return '';
  if (r >= 100000) return '${(r / 100000).toStringAsFixed(1)}L';
  if (r >= 1000) return '${(r / 1000).toStringAsFixed(1)}k';
  return r.round().toString();
}

/// Vertical bars with their values on top, labels under, and a dashed
/// average line, keyed under the chart with [avgLabel]. [hi]: the bar for
/// "now", in accent.
class BarChart extends StatelessWidget {
  const BarChart({super.key, required this.bars, this.hi, this.avgLabel});
  final List<(String label, int value)> bars;
  final int? hi;
  final String? avgLabel;
  static const height = 200.0;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final max = bars.fold(1, (m, b) => math.max(m, b.$2));
    final shown = bars.where((b) => b.$2 > 0).toList();
    final avg = bars.isEmpty ? 0.0 : bars.fold(0, (s, b) => s + b.$2) / bars.length;
    const top = 18.0, foot = 20.0; // value labels above, day labels below
    final plot = height - top - foot;
    final many = bars.length > 16;
    return Semantics(
      label: [for (final b in shown) '${b.$1}: ${rupees(b.$2, dec: false)}', ?avgLabel].join(', '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: height, child: _bars(hc, max, avg, plot, top, foot, many)),
            if (avgLabel != null && avg > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  spacing: 6,
                  children: [
                    CustomPaint(painter: _HDashPainter(hc.muted), size: const Size(16, 1)),
                    Text(avgLabel!, style: T.s.merge(T.num).copyWith(color: hc.muted)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _bars(HisaabColors hc, int max, double avg, double plot, double top, double foot, bool many) => Stack(
    children: [
      if (avg > 0) ...[
        Positioned(
          left: 0,
          right: 0,
          bottom: foot + plot * avg / max,
          child: CustomPaint(painter: _HDashPainter(hc.faint), size: const Size(double.infinity, 1)),
        ),
      ],
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: many ? 2 : 6,
        children: [
          for (final (i, (label, v)) in bars.indexed)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SizedBox(
                    height: top,
                    child: many
                        ? null
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(kShort(v), style: T.num.copyWith(fontSize: 10, color: hc.faint)),
                          ),
                  ),
                  Container(
                    height: math.max(2, plot * v / max),
                    decoration: BoxDecoration(
                      color: v == 0 ? hc.fill : (i == hi ? hc.accent : hc.ink),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4), bottom: Radius.circular(2)),
                    ),
                  ),
                  SizedBox(
                    height: foot,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: T.num.copyWith(
                            fontSize: 11,
                            height: 14 / 11,
                            fontWeight: i == hi ? FontWeight.w600 : FontWeight.w400,
                            color: i == hi ? hc.ink : hc.faint,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ],
  );
}

/// Two lines, money out (ink) and in (green), over the same months.
class InOutChart extends StatelessWidget {
  const InOutChart({super.key, required this.out, required this.inn});
  final List<int> out, inn;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 190,
      width: double.infinity,
      child: CustomPaint(painter: _LinePainter(out, inn, context.hc.ink, context.hc.down, context.hc.line)),
    ),
  );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.out, this.inn, this.outColor, this.inColor, this.grid);
  final List<int> out, inn;
  final Color outColor, inColor, grid;

  @override
  void paint(Canvas canvas, Size size) {
    final max = [...out, ...inn, 1].reduce(math.max) * 1.1;
    final g = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height - 4 - (size.height - 8) * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), g);
    }
    void line(List<int> vs, Color c) {
      if (vs.isEmpty) return;
      final p = Path();
      for (final (i, v) in vs.indexed) {
        final x = vs.length == 1 ? size.width / 2 : size.width * i / (vs.length - 1);
        final y = size.height - 4 - (size.height - 8) * v / max;
        i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
      }
      canvas.drawPath(
        p,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      final last = vs.length == 1 ? size.width / 2 : size.width;
      canvas.drawCircle(Offset(last, size.height - 4 - (size.height - 8) * vs.last / max), 3.5, Paint()..color = c);
    }

    line(inn, inColor);
    line(out, outColor);
  }

  @override
  bool shouldRepaint(_LinePainter o) => o.out != out || o.inn != inn || o.outColor != outColor;
}

/// A ring of shares, each in its colour, with a label in the middle.
class Donut extends StatelessWidget {
  const Donut({super.key, required this.parts, required this.center});
  final List<(Color, int)> parts;
  final Widget center;
  static const size = 180.0;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        ExcludeSemantics(
          child: CustomPaint(size: Size.square(size), painter: _DonutPainter(parts, context.hc.fill)),
        ),
        center,
      ],
    ),
  );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.parts, this.track);
  final List<(Color, int)> parts;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 18 / 132;
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - stroke / 2 - 4);
    canvas.drawArc(
      r,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    final total = parts.fold(0, (s, p) => s + p.$2);
    if (total == 0) return;
    final gap = parts.where((p) => p.$2 > 0).length > 1 ? .03 : 0.0;
    var a = -math.pi / 2;
    for (final (c, v) in parts) {
      if (v <= 0) continue;
      final sweep = math.pi * 2 * v / total;
      canvas.drawArc(
        r,
        a + gap / 2,
        math.max(0.001, sweep - gap),
        false,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      a += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter o) => o.parts != parts || o.track != track;
}

// ---------------------------------------------------------------------------
// Sheets, pages, snackbar

/// A modal sheet: floating 8 dp in from the edges, 28 dp corners, a grab
/// handle, the page's ground.
class LiteSheet extends StatelessWidget {
  const LiteSheet({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: hc.bg,
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [BoxShadow(color: Color(0x2E000000), blurRadius: 40, offset: Offset(0, -10))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 20,
                child: Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(color: hc.line, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ),
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// A modal sheet.
Future<R?> showHSheet<R>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<R>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (c) => LiteSheet(child: builder(c)),
);

/// One choice in a sheet: optional dot, label, a count, a tick when on.
class Opt extends StatelessWidget {
  const Opt(
    this.label, {
    super.key,
    required this.on,
    required this.onTap,
    this.dot,
    this.count,
    this.radio = false,
    this.last = false,
  });
  final String label;
  final bool on, radio, last;
  final Color? dot;
  final String? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return Semantics(
      checked: on,
      inMutuallyExclusiveGroup: radio,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: hc.line)),
          ),
          child: Row(
            spacing: 12,
            children: [
              if (dot != null) Dot(dot!),
              Expanded(
                child: Text(label, style: TextStyle(fontSize: 15, color: hc.ink)),
              ),
              if (count != null) Text(count!, style: T.s.copyWith(color: hc.faint)),
              SizedBox(width: 20, child: on ? Icon(Icons.check_rounded, size: 20, color: hc.accent) : null),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pushes a full-screen page that pops with a message, shown as a snackbar.
Future<void> openPage(BuildContext context, Widget page) async {
  final msg = await Navigator.of(context).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => page));
  if (msg != null && context.mounted) toast(context, msg);
}

/// A dialog with one text field per (label, hint); null when cancelled.
Future<List<String>?> askText(
  BuildContext context,
  String title,
  List<(String label, String hint)> fields, {
  String action = 'Add',
  TextInputType? keyboard,
  List<String> initial = const [],
}) async {
  final cs = [for (final (i, _) in fields.indexed) TextEditingController(text: initial.elementAtOrNull(i))];
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title, style: T.h),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          for (final (i, (label, hint)) in fields.indexed)
            TextField(
              controller: cs[i],
              autofocus: i == 0,
              keyboardType: i == fields.length - 1 ? keyboard : null,
              decoration: InputDecoration(labelText: label, hintText: hint),
              onSubmitted: i == fields.length - 1 ? (_) => Navigator.pop(d, true) : null,
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(d, true), child: Text(action)),
      ],
    ),
  );
  return ok == true ? [for (final c in cs) c.text.trim()] : null;
}

/// A snackbar: an ink pill.
void toast(BuildContext context, String msg) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      content: SnackPill(msg),
      duration: const Duration(seconds: 6),
      persist: false,
    ),
  );

/// The snackbar's pill; also the queue's "Filed · Undo" on the page.
class SnackPill extends StatelessWidget {
  const SnackPill(this.msg, {super.key, this.onUndo});
  final String msg;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: EdgeInsets.fromLTRB(18, 4, onUndo == null ? 18 : 6, 4),
      decoration: BoxDecoration(color: hc.ink, borderRadius: BorderRadius.circular(24)),
      child: Row(
        children: [
          Expanded(
            child: Text(
              msg,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: T.b.copyWith(color: hc.bg),
            ),
          ),
          if (onUndo != null)
            TextButton(
              onPressed: onUndo,
              style: TextButton.styleFrom(foregroundColor: hc.bg, minimumSize: const Size(0, 40)),
              child: const Text('Undo'),
            ),
        ],
      ),
    );
  }
}
