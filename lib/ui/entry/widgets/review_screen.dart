// Review: everything waiting on you, one at a time, then a summary.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/routing/routes.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/core/ui/scrollable_column.dart';
import 'package:tracker/ui/entry/view_models/entry_cubit.dart';
import 'package:tracker/ui/entry/view_models/review_cubit.dart';
import 'package:tracker/ui/entry/widgets/entry_form.dart';
import 'package:tracker/utils/format.dart';

/// Walks the pending items; each one leaves with Undo. Once none is left, a summary.
class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ReviewCubit>();
    return BlocBuilder<ReviewCubit, ReviewState>(
      builder: (context, s) {
        final q = s.current;
        if (q == null) return ReviewSummary(s);
        // A new key per item: each gets its own cubit, closed when it leaves.
        return BlocProvider(
          key: ValueKey(q.id),
          create: (c) => EntryCubit(
            c.read(),
            c.read(),
            c.read(),
            mode: switch (q.status) {
              TxnStatus.dup => EntryMode.dup,
              TxnStatus.unread => EntryMode.gaps,
              _ => EntryMode.capture,
            },
            t: q,
            inQueue: true,
          ),
          child: EntryForm(
            queue: (pos: s.position, n: s.n, skip: () => cubit.skip(q), snack: s.snack, undo: cubit.undo),
            onDone: (r) => cubit.move(q, r.outcome, r.msg, r.undo),
          ),
        );
      },
    );
  }
}

/// What the review did: the items by outcome, and what's left for later.
class ReviewSummary extends StatelessWidget {
  const ReviewSummary(this.s, {super.key});
  final ReviewState s;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, n = s.n;
    final filed = [...s.by(EntryOutcome.filed), ...s.auto], merged = s.by(EntryOutcome.merged);
    final filled = s.by(EntryOutcome.filled), ignored = s.by(EntryOutcome.notExpense);
    final skipped = s.by(EntryOutcome.skipped),
        kept = s.by(EntryOutcome.keptBoth),
        deleted = s.by(EntryOutcome.deleted);
    String names(List<Txn> ts) => ts.map((t) => t.name).join(', ');
    final rows = <(String, String)>[
      if (filed.isNotEmpty) ('${filed.length} filed', names(filed)),
      if (merged.isNotEmpty)
        (
          '${merged.length} duplicate merged',
          '${names(merged)} ${rupees(merged.first.paise, dec: false)} counted once',
        ),
      if (kept.isNotEmpty) ('${kept.length} kept as separate payments', names(kept)),
      if (filled.isNotEmpty) ('${filled.length} unreadable SMS filled in', rupees(filled.first.paise, dec: false)),
      if (deleted.isNotEmpty) ('${deleted.length} SMS deleted', rupees(deleted.first.paise, dec: false)),
      if (ignored.isNotEmpty) ('${ignored.length} not an expense', names(ignored)),
      if (skipped.isNotEmpty) ('${skipped.length} kept for later', names(skipped)),
    ];
    final sorted = n - skipped.length;
    final days = s.done.map((d) => d.$1.when).toList()..sort();
    final span = days.isEmpty || sameDay(days.first, days.last) ? '' : ' from ${dow(days.first)}–${dow(days.last)}';
    final at = s.checkIn;
    return LitePage(
      bar: NavBar(
        title: 'Review',
        center: true,
        leading: IBtn(icon: Icons.close_rounded, tooltip: 'Close review', onPressed: () => Navigator.pop(context)),
        actions: [BarAction('Done', onPressed: () => Navigator.pop(context))],
      ),
      body: ScrollableColumn(
        top: 16,
        children: [
          Row(
            spacing: 16,
            children: [
              const _Seal(),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    const Text('All caught up', style: T.tl),
                    Text(
                      n == 0
                          ? 'Nothing was waiting.'
                          : skipped.isEmpty
                          ? '$n of $n sorted. Nothing$span is left without a category.'
                          : '$sorted of $n sorted. The rest wait for the next check-in.',
                      style: T.b.copyWith(color: hc.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (rows.isNotEmpty) CardGroup([for (final (title, sub) in rows) Li(title: title, sub: sub)]),
          const SizedBox(height: 12),
          HBanner(
            icon: Icons.payments_outlined,
            title: 'Paid anything in cash today?',
            text: "SMS can't see cash or other-bank spends.",
            actions: [
              ('Nothing today', () => Navigator.pop(context)),
              (
                'Add cash spend',
                () {
                  final nav = Navigator.of(context)..pop();
                  addSpend(nav.overlay!.context);
                },
              ),
            ],
          ),
          if (at != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                'Next check-in tomorrow at ${hm12(at.hour, at.minute)}',
                textAlign: TextAlign.center,
                style: T.s.copyWith(color: hc.muted),
              ),
            ),
        ],
      ),
    );
  }
}

/// A round ink mark: done.
class _Seal extends StatelessWidget {
  const _Seal();

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 48,
    decoration: BoxDecoration(color: context.hc.ink, shape: BoxShape.circle),
    child: Icon(Icons.check_rounded, color: context.hc.bg),
  );
}
