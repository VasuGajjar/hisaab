// Analyse: search, filters and every chart.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/routing/routes.dart';
import 'package:tracker/ui/analyse/view_models/analyse_cubit.dart';
import 'package:tracker/ui/analyse/view_models/analyse_filters.dart';
import 'package:tracker/ui/analyse/widgets/analyse_views.dart';
import 'package:tracker/ui/analyse/widgets/filter_sheet.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/chips.dart';
import 'package:tracker/ui/core/ui/controls.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/core/ui/scrollable_column.dart';
import 'package:tracker/ui/core/ui/txn_list.dart';
import 'package:tracker/utils/format.dart';

class AnalyseScreen extends StatefulWidget {
  const AnalyseScreen({super.key});

  @override
  State<AnalyseScreen> createState() => _AnalyseScreenState();
}

class _AnalyseScreenState extends State<AnalyseScreen> {
  // The search box's text is the field's own; the cubit keeps what it said.
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, cubit = context.read<AnalyseCubit>();
    return BlocBuilder<AnalyseCubit, AnalyseState>(
      builder: (context, s) {
        final f = s.filters, sum = s.summary, rows = s.rows;
        return LitePage(
          bar: NavBar(
            title: 'Analyse',
            leading: const BackBtn(),
            actions: [
              if (f.anyOn)
                BarAction(
                  'Clear all',
                  onPressed: () {
                    _search.clear();
                    cubit.clearAll();
                  },
                ),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    Container(
                      height: 44,
                      padding: const EdgeInsets.only(left: 14, right: 4),
                      decoration: BoxDecoration(color: hc.fill, borderRadius: BorderRadius.circular(22)),
                      child: Row(
                        spacing: 10,
                        children: [
                          Icon(Icons.search_rounded, size: 18, color: hc.muted),
                          Expanded(
                            child: TextField(
                              controller: _search,
                              onChanged: cubit.setQuery,
                              style: TextStyle(fontSize: 15, color: hc.ink),
                              decoration: InputDecoration.collapsed(
                                hintText: 'Search payee, note, tag or UPI Ref',
                                hintStyle: TextStyle(color: hc.faint),
                              ),
                            ),
                          ),
                          if (f.query.isNotEmpty)
                            IBtn(
                              icon: Icons.close_rounded,
                              tooltip: 'Clear search',
                              size: 36,
                              onPressed: () {
                                _search.clear();
                                cubit.setQuery('');
                              },
                            ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        clipBehavior: Clip.none,
                        children: [
                          for (final (kind, label, on) in f.chips)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: FChip(label, on: on, onTap: () => openFilter(context, kind)),
                            ),
                        ],
                      ),
                    ),
                    VTabs<AnalyseView>(
                      value: f.view,
                      options: const [
                        (AnalyseView.list, 'List', Icons.format_list_bulleted_rounded),
                        (AnalyseView.daily, 'Daily', Icons.bar_chart_rounded),
                        (AnalyseView.monthly, 'Monthly', Icons.show_chart_rounded),
                        (AnalyseView.pie, 'Pie', Icons.donut_large_rounded),
                        (AnalyseView.categories, 'Categories', Icons.notes_rounded),
                        (AnalyseView.accounts, 'Accounts', Icons.account_balance_outlined),
                      ],
                      onChanged: cubit.setView,
                    ),
                    Container(
                      padding: const EdgeInsets.only(top: 2, bottom: 6),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: hc.line)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(plural(rows.length, 'payment'), style: T.s.copyWith(color: hc.muted)),
                          ),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: '${amt(sum.spent)} out'),
                                TextSpan(
                                  text: ' · ',
                                  style: TextStyle(color: hc.faint),
                                ),
                                TextSpan(
                                  text: '${amt(sum.inflow)} in',
                                  style: TextStyle(color: hc.down),
                                ),
                              ],
                            ),
                            style: T.s.merge(T.num).copyWith(color: hc.ink),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ScrollableColumn(
                  children: s.isEmpty
                      ? [
                          EmptyState(
                            title: 'Nothing here',
                            text: rows.isEmpty
                                ? 'Nothing matches these filters.'
                                : 'No spends match these filters, only money in.',
                          ),
                        ]
                      : switch (f.view) {
                          AnalyseView.list => dayGroups(rows, s.now, detail: true, onTap: (t) => openTxn(context, t)),
                          AnalyseView.daily => [DailyView(cubit.daily(), dateLabel: f.dateLabel)],
                          AnalyseView.monthly => [MonthlyView(cubit.monthly(), now: s.now)],
                          AnalyseView.pie => [PieView(sum)],
                          AnalyseView.categories => [CategoryBarsView(sum, onTap: cubit.showCategory)],
                          AnalyseView.accounts => [AccountsView(cubit.accounts())],
                        },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
