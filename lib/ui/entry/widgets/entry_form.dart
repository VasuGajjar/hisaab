// One item in one mode: a full-screen page for every add, edit and fix.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/core/ui/scrollable_column.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/ui/entry/view_models/entry_cubit.dart';
import 'package:tracker/ui/entry/widgets/entry_fields.dart';

/// Where the item sits in the review queue, and what the queue's buttons do.
typedef QueueInfo = ({int pos, int n, VoidCallback skip, String? snack, VoidCallback undo});

class EntryForm extends StatelessWidget {
  const EntryForm({super.key, required this.onDone, this.queue});

  /// Called with the result when the item is dealt with.
  final EntryDone onDone;

  /// Set when the item is one of the review queue's.
  final QueueInfo? queue;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, cubit = context.read<EntryCubit>(), queue = this.queue;
    return BlocBuilder<EntryCubit, EntryState>(
      builder: (context, s) {
        final missing = s.missing;
        return Scaffold(
          backgroundColor: hc.bg,
          body: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NavBar(
                  title: s.title,
                  center: true,
                  leading: IBtn(
                    icon: Icons.close_rounded,
                    tooltip: s.closeTooltip,
                    onPressed: () => Navigator.pop(context),
                  ),
                  actions: [
                    if (queue != null) ...[
                      Text('${queue.pos} of ${queue.n}', style: T.s.merge(T.num).copyWith(color: hc.muted)),
                      BarAction('Skip', onPressed: queue.skip),
                    ] else
                      Semantics(
                        label: missing,
                        child: BarAction(s.saveLabel, onPressed: missing == null ? () => onDone(cubit.save()) : null),
                      ),
                  ],
                ),
                if (queue != null)
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: (queue.pos - 1) / queue.n),
                    duration: const Duration(milliseconds: 250),
                    builder: (_, v, _) => LinearProgressIndicator(value: v, semanticsLabel: 'Review progress'),
                  ),
                Expanded(
                  child: ScrollableColumn(
                    top: 8,
                    children: [
                      for (final w in [
                        ?entryAttention(context, s, onDone),
                        ...entryFacts(context, s),
                        ...entryDetails(context, s, onDone),
                        ?entrySms(s),
                        ...entryFooter(context, s, onDone),
                      ])
                        Padding(padding: const EdgeInsets.only(bottom: 20), child: w),
                    ],
                  ),
                ),
                if (queue?.snack case final msg?)
                  Padding(
                    padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.paddingOf(context).bottom),
                    child: SnackPill(msg, onUndo: queue!.undo),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
