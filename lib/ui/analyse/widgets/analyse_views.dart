// The views Analyse shows the filtered payments in, besides the list: spend
// per day, money in and out by month, a category pie, category bars, and
// spend by account.
import 'package:flutter/material.dart';
import 'package:tracker/data/models/summary.dart';
import 'package:tracker/ui/analyse/view_models/analyse_filters.dart';
import 'package:tracker/ui/analyse/view_models/analyse_reports.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/charts.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/money.dart';
import 'package:tracker/ui/core/ui/txn_list.dart';
import 'package:tracker/utils/format.dart';

String _pct(int p, int of) => of == 0 ? '' : '${(p * 100 / of).round()}%';

/// A hairline under a row of a table.
BoxDecoration _rule(HisaabColors hc) => BoxDecoration(
  border: Border(bottom: BorderSide(color: hc.line)),
);

/// Spend per day (per week or month for longer spans), its average, and how
/// it compares with the period before.
class DailyView extends StatelessWidget {
  const DailyView(this.report, {super.key, required this.dateLabel});
  final DailyReport report;
  final String dateLabel;

  String _bucketName(DateTime start) => switch (report.unit) {
    BucketUnit.day => dowDayMon(start),
    BucketUnit.week => 'week of ${dayMon(start)}',
    BucketUnit.month => monthName(start),
  };

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, r = report, unit = r.unit.name, change = r.change;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        Eyebrow('Spend per $unit · $dateLabel'),
        const SizedBox(height: 12),
        BarChart(bars: r.bars, hi: r.hi, avgLabel: r.avg > 0 ? 'avg ${rupees(r.avg, dec: false)}' : null),
        const SizedBox(height: 8),
        for (final pair in [
          [_Stat(rupees(r.spent, dec: false), 'Spent'), _Stat(rupees(r.avg, dec: false), 'Average per $unit')],
          [
            _Stat(
              r.peak == 0 ? '–' : rupees(r.peak, dec: false),
              r.peak == 0 ? 'Biggest $unit' : 'Biggest · ${_bucketName(r.peakStart!)}',
            ),
            _Stat(
              change == null ? '–' : '${change >= 0 ? '↑' : '↓'} ${change.abs().round()}%',
              r.vsLastMonth ? 'vs the same days last month' : 'vs the ${r.days} days before',
              color: change == null ? null : (change > 0 ? hc.up : hc.down),
            ),
          ],
        ])
          Row(
            spacing: 16,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final s in pair) Expanded(child: s)],
          ),
      ],
    );
  }
}

/// Money in and out over the last 12 months, whatever the date filter.
class MonthlyView extends StatelessWidget {
  const MonthlyView(this.report, {super.key, required this.now});
  final MonthlyReport report;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, months = report.months, out = report.out, inn = report.inn;
    if (report.isEmpty) return const EmptyState(title: 'Nothing here', text: 'Nothing matches these filters.');
    Widget key(Color c, String l) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        Container(
          width: 16,
          height: 2.5,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
        ),
        Text(l, style: T.s.copyWith(color: hc.ink)),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        const Eyebrow('Money in and out · last 12 months'),
        const SizedBox(height: 12),
        Semantics(
          label: [
            for (final (i, m) in months.indexed)
              '${monthName(m)}: ${rupees(out[i], dec: false)} out, ${rupees(inn[i], dec: false)} in',
          ].join('; '),
          child: InOutChart(out: out, inn: inn),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [for (final m in months) Text(monthShort(m)[0], style: T.s.merge(T.num).copyWith(color: hc.faint))],
        ),
        const SizedBox(height: 10),
        Row(
          spacing: 16,
          children: [
            key(hc.ink, 'Out'),
            key(hc.down, 'In'),
            Flexible(
              child: Text(
                '${monthShort(now)} is 1–${now.day} ${monthShort(now)}',
                overflow: TextOverflow.ellipsis,
                style: T.s.copyWith(color: hc.faint),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final i in [9, 10, 11])
          Container(
            constraints: const BoxConstraints(minHeight: 40),
            decoration: _rule(hc),
            child: Row(
              children: [
                Expanded(
                  child: Text(monthName(months[i]), style: TextStyle(fontSize: 14, color: hc.ink)),
                ),
                SizedBox(
                  width: 96,
                  child: Text(
                    rupees(out[i], dec: false),
                    textAlign: TextAlign.end,
                    style: T.num.copyWith(color: hc.ink),
                  ),
                ),
                SizedBox(
                  width: 96,
                  child: Text(
                    rupees(inn[i], dec: false),
                    textAlign: TextAlign.end,
                    style: T.num.copyWith(color: hc.down),
                  ),
                ),
              ],
            ),
          ),
        const Note(
          'The date filter doesn’t apply here; the others do.',
          padding: EdgeInsets.only(top: 10),
          faint: true,
        ),
      ],
    );
  }
}

/// Share of spend by category, as a ring and a table.
class PieView extends StatelessWidget {
  const PieView(this.sum, {super.key});
  final Summary sum;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, bars = sum.bars;
    final total = bars.fold(0, (x, b) => x + b.paise);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        const Eyebrow('Share of spend by category'),
        const SizedBox(height: 16),
        Center(
          child: Donut(
            parts: [for (final b in bars) (b.cat?.of(context) ?? hc.faint, b.paise)],
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Spent', style: T.s.copyWith(color: hc.muted)),
                Text(
                  amt(sum.spent),
                  style: T.num.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: hc.ink),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        for (final b in bars)
          Container(
            constraints: const BoxConstraints(minHeight: 40),
            decoration: _rule(hc),
            child: Row(
              spacing: 10,
              children: [
                Dot(b.cat?.of(context) ?? hc.faint, square: true),
                Expanded(
                  child: Text(b.cat?.full ?? 'No category yet', style: TextStyle(fontSize: 14, color: hc.ink)),
                ),
                SizedBox(
                  width: 40,
                  child: Text(
                    _pct(b.paise, total),
                    textAlign: TextAlign.end,
                    style: T.s.copyWith(color: hc.faint),
                  ),
                ),
                SizedBox(
                  width: 84,
                  child: Text(
                    amt(b.paise),
                    textAlign: TextAlign.end,
                    style: T.num.copyWith(fontSize: 14, fontWeight: FontWeight.w500, color: hc.ink),
                  ),
                ),
              ],
            ),
          ),
        if (sum.refunds > 0 || sum.own > 0)
          Note(
            'A payment under several categories counts in full under each.'
            '${sum.refunds > 0 ? ' Refunds are netted out.' : ''}',
            padding: const EdgeInsets.only(top: 10),
            faint: true,
          ),
      ],
    );
  }
}

/// Every category with its share of the spend as a bar; a tap filters to it.
class CategoryBarsView extends StatelessWidget {
  const CategoryBarsView(this.sum, {super.key, required this.onTap});
  final Summary sum;

  /// Called with the tapped category's filter key.
  final void Function(String key) onTap;

  @override
  Widget build(BuildContext context) {
    final bars = sum.bars;
    final max = bars.isEmpty ? 0 : bars.first.paise;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        for (final b in bars)
          CatBar(b, of: max, share: _pct(b.paise, sum.spent), onTap: () => onTap(b.cat?.key ?? uncKey)),
      ],
    );
  }
}

/// Spend by account.
class AccountsView extends StatelessWidget {
  const AccountsView(this.accounts, {super.key});
  final List<AccountSpend> accounts;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final max = accounts.fold(1, (m, a) => a.spent > m ? a.spent : m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 18),
        const Eyebrow('Spend by account'),
        const SizedBox(height: 4),
        for (final a in accounts)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              spacing: 8,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        a.name,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: hc.ink),
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: amt(a.spent)),
                          TextSpan(
                            text: ' · ${a.count}×',
                            style: T.s.copyWith(color: hc.faint),
                          ),
                        ],
                      ),
                      style: T.num.copyWith(fontSize: 14, color: hc.ink),
                    ),
                  ],
                ),
                Track(a.spent / max, height: 8),
              ],
            ),
          ),
      ],
    );
  }
}

/// A number and what it is, over a hairline.
class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, {this.color});
  final String value, label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: hc.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: T.num.copyWith(
                fontSize: 20,
                height: 26 / 20,
                fontWeight: FontWeight.w500,
                letterSpacing: -.3,
                color: color ?? hc.ink,
              ),
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.s.copyWith(color: hc.muted),
          ),
        ],
      ),
    );
  }
}
