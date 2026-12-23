// The body of a page: widgets stacked down the screen, scrolling.
import 'package:flutter/material.dart';

/// [children] 24 dp in from the sides, scrolling, with [bottom] dp clear of
/// the system bar under them.
class ScrollableColumn extends StatelessWidget {
  const ScrollableColumn({super.key, required this.children, this.top = 0, this.bottom = 32});
  final List<Widget> children;
  final double top, bottom;

  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.fromLTRB(24, top, 24, bottom + MediaQuery.paddingOf(context).bottom),
    children: children,
  );
}
