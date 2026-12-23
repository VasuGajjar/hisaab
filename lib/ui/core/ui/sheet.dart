// Modal sheets and the choice row inside one.

import 'package:flutter/material.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/money.dart';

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

/// The padding of a sheet's contents, clear of the system bar. [keyboard]:
/// for a sheet with a text field, it scrolls and rises above the keyboard.
class SheetBody extends StatelessWidget {
  const SheetBody({super.key, required this.child, this.keyboard = false});
  final Widget child;
  final bool keyboard;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + (keyboard ? MediaQuery.viewInsetsOf(context).bottom : 0)),
      child: keyboard ? SingleChildScrollView(child: child) : child,
    ),
  );
}
