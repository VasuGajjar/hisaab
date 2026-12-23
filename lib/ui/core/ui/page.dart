// Page chrome: the ground, the screen frame and the 56 dp bar.

import 'package:flutter/material.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/scrollable_column.dart';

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

/// A pushed page: back button, title, an optional text action in the bar,
/// and the children scrolling under it.
class SubPage extends StatelessWidget {
  const SubPage(this.title, this.children, {super.key, this.action});
  final String title;
  final List<Widget> children;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) => LitePage(
    bar: NavBar(
      title: title,
      leading: const BackBtn(),
      actions: [if (action case (final l, final f)) BarAction(l, onPressed: f)],
    ),
    body: ScrollableColumn(children: children),
  );
}
