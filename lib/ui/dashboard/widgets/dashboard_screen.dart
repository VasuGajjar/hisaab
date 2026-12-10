// The dashboard: this month's money out and in, then two tabs: the payments
// day by day, and where the money went. Search, filters and every chart live
// in Analyse.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/data/models/summary.dart';
import 'package:tracker/routing/routes.dart';
import 'package:tracker/ui/analyse/view_models/analyse_filters.dart';
import 'package:tracker/screens/entry.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/controls.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/ui/core/ui/txn_list.dart';
import 'package:tracker/ui/dashboard/view_models/dashboard_cubit.dart';
import 'package:tracker/ui/dashboard/widgets/dashboard_cards.dart';
import 'package:tracker/utils/format.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  Future<void> _turnOn(BuildContext context) async {
    final why = await context.read<DashboardCubit>().turnOnSms();
    if (why != null && context.mounted) toast(context, why);
  }

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, cubit = context.read<DashboardCubit>();
    return BlocBuilder<DashboardCubit, DashboardState>(
      builder: (context, s) {
        final now = s.now, rows = s.rows;
        return Scaffold(
          backgroundColor: hc.bg,
          body: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                NavBar(
                  title: monthName(now),
                  actions: [
                    IBtn(
                      icon: Icons.search_rounded,
                      tooltip: 'Search and analyse',
                      onPressed: () => go(context, Routes.analyse()),
                    ),
                    IBtn(icon: Icons.tune_rounded, tooltip: 'Settings', onPressed: () => go(context, Routes.settings())),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      MonthTotals(s.summary),
                      if (s.queue.isNotEmpty)
                        WaitingBar(s.queue, s.pending, onTap: () => openQueue(context)),
                      const SizedBox(height: 14),
                      TextTabs(tabs: const ['Activity', 'Categories'], index: s.tab, onTap: cubit.setTab),
                    ],
                  ),
                ),
                Expanded(
                  // A sideways fling switches tab, sliding like a tap on it does.
                  // ponytail: flips on release, doesn't follow the finger; a
                  // PageView per tab would, at the cost of two scroll positions.
                  child: GestureDetector(
                    onHorizontalDragEnd: (d) => cubit.fling(d.primaryVelocity ?? 0),
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(24, 0, 24, 104 + MediaQuery.paddingOf(context).bottom),
                      children: [
                        if (!s.smsOn)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: SmsOffBanner(lastCapture: s.lastCapture, onTurnOn: () => _turnOn(context)),
                          ),
                        TabSwitch(
                          index: s.tab,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: s.tab == 0
                                ? [
                                    if (s.isEmpty && s.smsOn)
                                      WaitingForFirst(
                                        accounts: s.accounts,
                                        reminderOn: s.reminderOn,
                                        reminderAt: s.reminderAt,
                                      )
                                    else if (rows.isEmpty)
                                      EmptyState(
                                        title: 'Nothing yet this month',
                                        text: 'Payments from ${monthName(now)} show up here.',
                                      )
                                    else
                                      ...dayGroups(rows, now, onTap: (t) => openTxn(context, t)),
                                  ]
                                : _categories(context, s.summary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          floatingActionButton: Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 4),
            child: IBtn(
              icon: Icons.add_rounded,
              tooltip: 'Add an expense or income',
              kind: IBtnKind.solid,
              size: 56,
              onPressed: () => addSpend(context),
            ),
          ),
        );
      },
    );
  }

  /// Every category this month, biggest first, with its share as a bar.
  List<Widget> _categories(BuildContext context, Summary sum) {
    final hc = context.hc, bars = sum.bars;
    if (bars.isEmpty) return [const EmptyState(title: 'No spends yet', text: 'Where your money goes shows up here.')];
    final max = bars.first.paise;
    final notCounted = [
      if (sum.own > 0) '${rupees(sum.own, dec: false)} to own accounts',
      if (sum.refunds > 0) '${rupees(sum.refunds, dec: false)} in refunds netted out',
    ];
    return [
      const SizedBox(height: 6),
      for (final b in bars)
        CatBar(
          b,
          of: max,
          onTap: () => go(context, Routes.analyse(cats: {b.cat?.key ?? uncKey})),
        ),
      if (notCounted.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text('Not counted: ${notCounted.join(' · ')}.', style: T.s.copyWith(color: hc.faint)),
        ),
    ];
  }
}
