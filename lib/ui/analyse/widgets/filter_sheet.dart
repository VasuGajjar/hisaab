// The sheets behind Analyse's filter chips, the range calendar and the
// amount range.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/ui/analyse/view_models/analyse_cubit.dart';
import 'package:tracker/ui/analyse/view_models/analyse_filters.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/chips.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/sheet.dart';
import 'package:tracker/utils/format.dart';

/// Opens the sheet for one filter chip. The sheet is its own route, so it
/// is handed the screen's cubit.
Future<void> openFilter(BuildContext context, FilterKind kind) {
  final cubit = context.read<AnalyseCubit>();
  return showHSheet<void>(context, (_) => BlocProvider.value(value: cubit, child: FilterSheet(kind)));
}

class FilterSheet extends StatelessWidget {
  const FilterSheet(this.kind, {super.key});
  final FilterKind kind;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AnalyseCubit>();
    return BlocBuilder<AnalyseCubit, AnalyseState>(
      builder: (c, s) {
        final hc = c.hc, f = s.filters;
        final (String title, String hint, List<Widget> opts, Widget? extra, VoidCallback clear) = switch (kind) {
          FilterKind.date => (
            'Date',
            f.date == DateFilter.custom ? f.calendarHint : '',
            [
              for (final (i, MapEntry(key: d, value: l)) in AnalyseFilters.dateNames.entries.indexed)
                Opt(
                  l,
                  on: f.date == d,
                  radio: true,
                  last: i == AnalyseFilters.dateNames.length - 1,
                  onTap: () => cubit.setDate(d),
                ),
            ],
            f.date == DateFilter.custom ? RangeCalendar(s) : null,
            cubit.clearDate,
          ),
          FilterKind.cat => (
            'Category',
            'pick any',
            [
              for (final (i, (key, label, color)) in [
                for (final x in cats) (x.key, x.short, x.of(c)),
                (uncKey, 'No category yet', hc.faint),
                (incKey, 'Money in', hc.down),
              ].indexed)
                Opt(
                  label,
                  dot: color,
                  on: f.cats.contains(key),
                  count: '${s.countInSpan((t) => catKeys(t).contains(key))}',
                  last: i == cats.length + 1,
                  onTap: () => cubit.toggleCategory(key),
                ),
            ],
            null,
            cubit.clearCategories,
          ),
          FilterKind.tags => (
            'Tags',
            'pick any',
            [
              if (cubit.tagsInUse.isEmpty)
                const Note('No tags yet. Add them on a payment.', padding: EdgeInsets.symmetric(vertical: 12)),
              for (final (i, tag) in cubit.tagsInUse.indexed)
                Opt(
                  '#$tag',
                  on: f.tags.contains(tag),
                  count: '${s.countInSpan((t) => t.tags.contains(tag))}',
                  last: i == cubit.tagsInUse.length - 1,
                  onTap: () => cubit.toggleTag(tag),
                ),
            ],
            null,
            cubit.clearTags,
          ),
          FilterKind.note => (
            'Notes',
            'search covers note text',
            [
              for (final (i, MapEntry(key: v, value: l)) in AnalyseFilters.noteNames.entries.indexed)
                Opt(
                  l,
                  on: f.note == v,
                  radio: true,
                  last: i == AnalyseFilters.noteNames.length - 1,
                  onTap: () => cubit.setNote(v),
                ),
            ],
            null,
            () => cubit.setNote(NoteFilter.any),
          ),
          FilterKind.amount => (
            'Amount',
            'per payment',
            [
              for (final (i, MapEntry(key: v, value: l)) in AnalyseFilters.amountNames.entries.indexed)
                Opt(
                  l,
                  on: f.amount == v,
                  radio: true,
                  last: i == AnalyseFilters.amountNames.length - 1,
                  onTap: () => cubit.setAmount(v),
                ),
            ],
            f.amount == AmountFilter.custom ? AmountRange(s) : null,
            cubit.clearAmount,
          ),
          FilterKind.account => (
            'Account',
            'pick any',
            [
              for (final (i, a) in cubit.accountChoices.indexed)
                Opt(
                  a,
                  on: f.accounts.contains(a),
                  count: '${s.countInSpan((t) => t.acct == a)}',
                  last: i == cubit.accountChoices.length - 1,
                  onTap: () => cubit.toggleAccount(a),
                ),
            ],
            null,
            cubit.clearAccounts,
          ),
        };

        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(title, style: T.h)),
                      Text(hint, style: T.s.copyWith(color: hc.muted)),
                    ],
                  ),
                  Column(children: opts),
                  ?extra,
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            clear();
                            Navigator.pop(c);
                          },
                          child: const Text('Clear'),
                        ),
                      ),
                      Expanded(
                        child: FilledButton(onPressed: () => Navigator.pop(c), child: Text('Show ${s.rows.length}')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One month of days; tap a start day, then an end day.
class RangeCalendar extends StatelessWidget {
  const RangeCalendar(this.state, {super.key});
  final AnalyseState state;

  @override
  Widget build(BuildContext c) {
    final cubit = c.read<AnalyseCubit>(), filters = state.filters, now = state.now;
    final hc = c.hc, m = filters.calMonth, today = dayStart(now);
    final lead = DateTime(m.year, m.month).weekday % 7; // Sunday first
    final len = DateTime(m.year, m.month + 1, 0).day;
    final f = filters.from, t = filters.to ?? filters.from;
    final lo = f == null ? null : (t!.isBefore(f) ? t : f), hi = f == null ? null : (t!.isBefore(f) ? f : t);
    Widget day(int n) {
      final d = DateTime(m.year, m.month, n);
      final fut = d.isAfter(today);
      final inR = lo != null && !d.isBefore(lo) && !d.isAfter(hi!);
      final end = (f != null && sameDay(d, f)) || (t != null && sameDay(d, t));
      return Semantics(
        button: true,
        selected: inR,
        enabled: !fut,
        label: dowDayMon(d),
        excludeSemantics: true,
        child: InkWell(
          onTap: fut ? null : () => cubit.pickDay(d),
          customBorder: const CircleBorder(),
          child: Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: inR && !end ? hc.accentSoft : null),
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: end ? hc.accent : null, shape: BoxShape.circle),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$n',
                    style: T.num.copyWith(
                      fontSize: 14,
                      fontWeight: end ? FontWeight.w600 : FontWeight.w400,
                      color: fut ? hc.faint : (end ? (c.isDark ? hc.bg : Colors.white) : (inR ? hc.accent : hc.ink)),
                    ),
                  ),
                  if (sameDay(d, today) && !end)
                    Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(color: hc.accent, shape: BoxShape.circle),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox(height: 40),
      for (var n = 1; n <= len; n++) day(n),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox(height: 40));
    }
    final latest = monthStart(now);
    return Column(
      spacing: 4,
      children: [
        Row(
          children: [
            IBtn(
              icon: Icons.chevron_left_rounded,
              tooltip: 'Previous month',
              size: 40,
              onPressed: () => cubit.moveCalendar(-1),
            ),
            Expanded(
              child: Text(
                '${monthName(m)} ${m.year}',
                textAlign: TextAlign.center,
                style: T.l.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            IBtn(
              icon: Icons.chevron_right_rounded,
              tooltip: 'Next month',
              size: 40,
              onPressed: m.isBefore(latest) ? () => cubit.moveCalendar(1) : null,
            ),
          ],
        ),
        Row(
          children: [
            for (final d in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
              Expanded(
                child: Text(
                  d,
                  textAlign: TextAlign.center,
                  style: T.s.copyWith(fontWeight: FontWeight.w600, color: hc.faint),
                ),
              ),
          ],
        ),
        for (var r = 0; r < cells.length; r += 7)
          Row(children: [for (final w in cells.sublist(r, r + 7)) Expanded(child: w)]),
      ],
    );
  }
}

/// Min and max boxes, a bar for the range, and quick picks.
class AmountRange extends StatefulWidget {
  const AmountRange(this.state, {super.key});
  final AnalyseState state;

  @override
  State<AmountRange> createState() => _AmountRangeState();
}

class _AmountRangeState extends State<AmountRange> {
  late final _min = TextEditingController(text: widget.state.filters.minText);
  late final _max = TextEditingController(text: widget.state.filters.maxText);

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  void _changed() => context.read<AnalyseCubit>().setBounds(_min.text, _max.text);

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, f = widget.state.filters;
    final (lo, hi) = f.bounds;
    Widget box(String label, TextEditingController ctl, String hint) => Expanded(
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: hc.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: hc.line),
        ),
        child: Row(
          spacing: 8,
          children: [
            Text(label, style: T.s.copyWith(color: hc.muted)),
            Expanded(
              child: TextField(
                controller: ctl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                onChanged: (_) => _changed(),
                style: T.num.copyWith(fontSize: 15, color: hc.ink),
                decoration: InputDecoration.collapsed(
                  hintText: hint,
                  hintStyle: TextStyle(color: hc.faint),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final a = ((lo ?? 0) / 2000).clamp(0.0, 1.0), b = ((hi ?? 2000) / 2000).clamp(0.0, 1.0);
    return Column(
      spacing: 12,
      children: [
        Row(
          spacing: 12,
          children: [
            box('Min ${currency.symbol.trim()}', _min, '0'),
            Text('–', style: TextStyle(color: hc.faint)),
            box('Max ${currency.symbol.trim()}', _max, 'no limit'),
          ],
        ),
        ExcludeSemantics(
          child: LayoutBuilder(
            builder: (_, k) => SizedBox(
              height: 6,
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(color: hc.fill, borderRadius: BorderRadius.circular(3)),
                  ),
                  Positioned(
                    left: k.maxWidth * math.min(a, b),
                    width: k.maxWidth * (b - a).abs(),
                    top: 0,
                    bottom: 0,
                    child: Container(
                      decoration: BoxDecoration(color: hc.accent, borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final l in [whole(0), whole(1000), '${whole(2000)}+'])
              Text(l, style: T.s.merge(T.num).copyWith(color: hc.faint)),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (l, h, label) in [
              ('0', '250', '${whole(0)}–250'),
              ('250', '1000', '${whole(250)}–1,000'),
              ('1000', '', '${whole(1000)}+'),
            ])
              HChip(
                label,
                kind: f.minText == l && f.maxText == h ? ChipKind.sel : ChipKind.plain,
                onTap: () {
                  _min.text = l;
                  _max.text = h;
                  _changed();
                },
              ),
          ],
        ),
      ],
    );
  }
}
