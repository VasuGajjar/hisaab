// Cards, list rows, banners and section labels.

import 'package:flutter/material.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/controls.dart';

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

/// Rows on one card, a hairline between each.
class CardGroup extends StatelessWidget {
  const CardGroup(this.rows, {super.key});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => HCard(
    child: Column(
      children: [
        for (final (i, r) in rows.indexed) ...[if (i > 0) const LiDivider(), r],
      ],
    ),
  );
}
