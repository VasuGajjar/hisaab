// Switches, segmented controls and tabs.

import 'package:flutter/material.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';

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
