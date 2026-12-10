// Analyse: search, filters and every chart. Filters narrow the payments;
// the view shows them as a list, spend per day, money in and out by month,
// a category pie, category bars, or spend by account.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/summary.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/utils/format.dart';
import 'package:tracker/config/dependencies.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/charts.dart';
import 'package:tracker/ui/core/ui/chips.dart';
import 'package:tracker/ui/core/ui/controls.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/money.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/core/ui/sheet.dart';
import 'package:tracker/screens/home.dart';

/// Category filter keys for "no category yet" and "money in".
const uncKey = '_unc', incKey = '_inc';

enum AnalyseView { list, daily, monthly, pie, categories, accounts }

enum _Date { month, week, today, lastMonth, year, custom }

enum _Amt { any, low, mid, high, custom }

enum _Note { any, has, none }

String _inr(int p) => rupees(p, dec: p % 100 != 0);

/// Whole units, no paise: 250 → "₹250".
String _whole(int n) => rupees(n * 100, dec: false);
String _plural(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

/// The category filter keys a payment answers to.
Set<String> _catKeys(Txn t) => switch (t.status) {
  TxnStatus.filed => {?t.cat?.key, for (final (c, _) in t.splits) c.key},
  TxnStatus.needs => {uncKey},
  TxnStatus.credit => {incKey},
  _ => const {},
};

class AnalyseScreen extends StatefulWidget {
  const AnalyseScreen({super.key, this.cats = const {}, this.view = AnalyseView.list});

  /// Category keys to start filtered to ([uncKey], [incKey] included).
  final Set<String> cats;
  final AnalyseView view;

  @override
  State<AnalyseScreen> createState() => _AnalyseScreenState();
}

class _AnalyseScreenState extends State<AnalyseScreen> {
  String _q = '';
  _Date _date = _Date.month;
  DateTime? _from, _to; // a custom range, both days included
  late DateTime _calMonth = monthStart(context.ledger.now());
  late Set<String> _cats = {...widget.cats};
  final _tags = <String>{}, _accts = <String>{};
  _Note _note = _Note.any;
  _Amt _amt = _Amt.any;
  final _min = TextEditingController(), _max = TextEditingController();
  late AnalyseView _view = widget.view;
  final _search = TextEditingController();

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    _search.dispose();
    super.dispose();
  }

  static const _dates = {
    _Date.month: 'This month',
    _Date.week: 'Last 7 days',
    _Date.today: 'Today',
    _Date.lastMonth: 'Last month',
    _Date.year: 'This year',
    _Date.custom: 'Custom range',
  };

  // A getter: the labels carry the chosen currency.
  static Map<_Amt, String> get _amts => {
    _Amt.any: 'Any amount',
    _Amt.low: 'Under ${_whole(250)}',
    _Amt.mid: '${_whole(250)} – ${_whole(1000)}',
    _Amt.high: 'Over ${_whole(1000)}',
    _Amt.custom: 'Custom range',
  };

  static const _notes = {_Note.any: 'Any', _Note.has: 'Has a note', _Note.none: 'No note'};

  /// [from, to) for the date filter.
  (DateTime, DateTime) _span(DateTime now) {
    final d = dayStart(now), y = now.year, m = now.month;
    return switch (_date) {
      _Date.month => (DateTime(y, m), DateTime(y, m + 1)),
      _Date.week => (DateTime(y, m, d.day - 6), DateTime(y, m, d.day + 1)),
      _Date.today => (d, DateTime(y, m, d.day + 1)),
      _Date.lastMonth => (DateTime(y, m - 1), DateTime(y, m)),
      _Date.year => (DateTime(y), DateTime(y + 1)),
      _Date.custom => (
        _from ?? DateTime(y, m),
        _to == null ? DateTime(y, m + 1) : DateTime(_to!.year, _to!.month, _to!.day + 1),
      ),
    };
  }

  String _dateLabel() {
    if (_date != _Date.custom) return _dates[_date]!;
    final f = _from, t = _to;
    if (f == null) return 'Custom range';
    if (t == null || sameDay(f, t)) return dayMon(f);
    return f.month == t.month && f.year == t.year ? '${f.day} – ${dayMon(t)}' : '${dayMon(f)} – ${dayMon(t)}';
  }

  (double?, double?) get _bounds => (double.tryParse(_min.text), double.tryParse(_max.text));

  String _amtLabel() {
    if (_amt != _Amt.custom) return _amts[_amt]!;
    final (lo, hi) = _bounds;
    if (lo != null && hi != null) return '${_whole(lo.round())} – ${_whole(hi.round())}';
    if (lo != null) return '${_whole(lo.round())} or more';
    if (hi != null) return 'Up to ${_whole(hi.round())}';
    return 'Custom range';
  }

  bool _amtOk(int paise) {
    final r = paise / 100;
    final (lo, hi) = _bounds;
    return switch (_amt) {
      _Amt.any => true,
      _Amt.low => r < 250,
      _Amt.mid => r >= 250 && r <= 1000,
      _Amt.high => r > 1000,
      _Amt.custom => (lo == null || r >= lo) && (hi == null || r <= hi),
    };
  }

  /// Every filter but the date.
  bool _keep(Txn t) {
    final q = _q.trim().toLowerCase();
    return _amtOk(t.paise) &&
        switch (_note) {
          _Note.any => true,
          _Note.has => t.note.isNotEmpty,
          _Note.none => t.note.isEmpty,
        } &&
        (_cats.isEmpty || _catKeys(t).any(_cats.contains)) &&
        (_accts.isEmpty || _accts.contains(t.acct)) &&
        (_tags.isEmpty || t.tags.any(_tags.contains)) &&
        (q.isEmpty ||
            [t.name, t.vpa, t.ref, t.note, t.cat?.full ?? '', ...t.tags].any((s) => s.toLowerCase().contains(q)));
  }

  bool get _anyOn =>
      _date != _Date.month ||
      _cats.isNotEmpty ||
      _tags.isNotEmpty ||
      _note != _Note.any ||
      _amt != _Amt.any ||
      _accts.isNotEmpty ||
      _q.trim().isNotEmpty;

  void _clearAll() => setState(() {
    _date = _Date.month;
    _from = _to = null;
    _cats = {};
    _tags.clear();
    _accts.clear();
    _note = _Note.any;
    _amt = _Amt.any;
    _min.clear();
    _max.clear();
    _q = '';
    _search.clear();
  });

  String _multi(Set<String> on, String name, String Function(String) one) =>
      on.isEmpty ? name : (on.length == 1 ? one(on.single) : '$name · ${on.length}');

  String _catName(String k) => switch (k) {
    uncKey => 'No category',
    incKey => 'Money in',
    _ => catOf(k)?.short ?? k,
  };

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, s = context.ledger, now = s.now();
    final (from, to) = _span(now);
    final rows = s.transactions.between(from, to).where(_keep).toList();
    final sum = Summary(rows, s.transactions.txn);
    final chips = <(String, String, bool)>[
      ('date', _dateLabel(), _date != _Date.month),
      ('cat', _multi(_cats, 'Category', _catName), _cats.isNotEmpty),
      ('tags', _multi(_tags, 'Tags', (t) => '#$t'), _tags.isNotEmpty),
      ('note', _note == _Note.any ? 'Notes' : _notes[_note]!, _note != _Note.any),
      ('amt', _amt == _Amt.any ? 'Amount' : _amtLabel(), _amt != _Amt.any),
      ('acct', _multi(_accts, 'Account', (a) => a), _accts.isNotEmpty),
    ];
    // Monthly reaches past the date filter; the spend views need a spend.
    final none = switch (_view) {
      AnalyseView.monthly => false,
      AnalyseView.list || AnalyseView.daily => rows.isEmpty,
      _ => sum.spent == 0,
    };

    return LitePage(
      bar: NavBar(
        title: 'Analyse',
        leading: const BackBtn(),
        actions: [if (_anyOn) BarAction('Clear all', onPressed: _clearAll)],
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
                          onChanged: (v) => setState(() => _q = v),
                          style: TextStyle(fontSize: 15, color: hc.ink),
                          decoration: InputDecoration.collapsed(
                            hintText: 'Search payee, note, tag or UPI Ref',
                            hintStyle: TextStyle(color: hc.faint),
                          ),
                        ),
                      ),
                      if (_q.isNotEmpty)
                        IBtn(
                          icon: Icons.close_rounded,
                          tooltip: 'Clear search',
                          size: 36,
                          onPressed: () => setState(() {
                            _q = '';
                            _search.clear();
                          }),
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
                      for (final (k, label, on) in chips)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FChip(label, on: on, onTap: () => _sheet(k)),
                        ),
                    ],
                  ),
                ),
                VTabs<AnalyseView>(
                  value: _view,
                  options: const [
                    (AnalyseView.list, 'List', Icons.format_list_bulleted_rounded),
                    (AnalyseView.daily, 'Daily', Icons.bar_chart_rounded),
                    (AnalyseView.monthly, 'Monthly', Icons.show_chart_rounded),
                    (AnalyseView.pie, 'Pie', Icons.donut_large_rounded),
                    (AnalyseView.categories, 'Categories', Icons.notes_rounded),
                    (AnalyseView.accounts, 'Accounts', Icons.account_balance_outlined),
                  ],
                  onChanged: (v) => setState(() => _view = v),
                ),
                Container(
                  padding: const EdgeInsets.only(top: 2, bottom: 6),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: hc.line)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(_plural(rows.length, 'payment'), style: T.s.copyWith(color: hc.muted)),
                      ),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: '${_inr(sum.spent)} out'),
                            TextSpan(
                              text: ' · ',
                              style: TextStyle(color: hc.faint),
                            ),
                            TextSpan(
                              text: '${_inr(sum.inflow)} in',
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
            child: ListView(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 32 + MediaQuery.paddingOf(context).bottom),
              children: none
                  ? [
                      EmptyState(
                        title: 'Nothing here',
                        text: rows.isEmpty
                            ? 'Nothing matches these filters.'
                            : 'No spends match these filters, only money in.',
                      ),
                    ]
                  : switch (_view) {
                      AnalyseView.list => dayGroups(context, rows, now, detail: true),
                      AnalyseView.daily => _daily(context, s, rows, from, to, now),
                      AnalyseView.monthly => _monthly(context, s, now),
                      AnalyseView.pie => _pie(context, sum),
                      AnalyseView.categories => _catBars(context, sum),
                      AnalyseView.accounts => _accounts(context, s, rows),
                    },
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Views

  /// Spend per day (per week or month for longer spans), its average, and
  /// how it compares with the period before.
  List<Widget> _daily(BuildContext context, Ledger s, List<Txn> rows, DateTime from, DateTime to, DateTime now) {
    final hc = context.hc, today = dayStart(now);
    final end = to.isAfter(today) ? DateTime(today.year, today.month, today.day + 1) : to;
    final days = math.max(1, (end.difference(from).inHours / 24).round());
    final unit = days <= 31 ? 'day' : (days <= 124 ? 'week' : 'month');
    final buckets = <(DateTime, DateTime, String)>[];
    if (unit == 'month') {
      for (var m = DateTime(from.year, from.month); m.isBefore(to); m = nextMonth(m)) {
        buckets.add((m, nextMonth(m), monthShort(m)[0]));
      }
    } else {
      final step = unit == 'day' ? 1 : 7;
      final last = end; // up to today: the rest of the month is empty
      for (var d = from; d.isBefore(last); d = DateTime(d.year, d.month, d.day + step)) {
        buckets.add((d, DateTime(d.year, d.month, d.day + step), unit == 'day' ? '${d.day}' : '${d.day}/${d.month}'));
      }
    }
    final values = [
      for (final (a, b, _) in buckets)
        Summary(rows.where((t) => !t.when.isBefore(a) && t.when.isBefore(b)), s.transactions.txn).spent,
    ];
    final hi = buckets.indexWhere((b) => !now.isBefore(b.$1) && now.isBefore(b.$2));
    final past = [
      for (final (i, (a, _, _)) in buckets.indexed)
        if (!a.isAfter(now)) values[i],
    ];
    final avg = past.isEmpty ? 0 : past.fold(0, (x, v) => x + v) ~/ past.length;
    final spent = Summary(rows, s.transactions.txn).spent;
    final peak = values.isEmpty ? 0 : values.reduce(math.max);
    final peakAt = values.indexOf(peak);

    // The same span just before: the same days of last month for a month.
    final monthly = _date == _Date.month || _date == _Date.lastMonth;
    final (pFrom, pTo) = monthly
        ? (DateTime(from.year, from.month - 1, from.day), DateTime(end.year, end.month - 1, end.day))
        : (from.subtract(end.difference(from)), from);
    final before = Summary(s.transactions.between(pFrom, pTo).where(_keep), s.transactions.txn).spent;
    final change = before == 0 ? null : (spent - before) * 100 / before;

    final title = switch (unit) {
      'day' => 'Spend per day · ${_dateLabel()}',
      'week' => 'Spend per week · ${_dateLabel()}',
      _ => 'Spend per month · ${_dateLabel()}',
    };
    return [
      const SizedBox(height: 18),
      Eyebrow(title),
      const SizedBox(height: 12),
      BarChart(
        bars: [for (final (i, b) in buckets.indexed) (b.$3, values[i])],
        hi: hi < 0 ? null : hi,
        avgLabel: avg > 0 ? 'avg ${rupees(avg, dec: false)}' : null,
      ),
      const SizedBox(height: 8),
      for (final pair in [
        [_Stat(rupees(spent, dec: false), 'Spent'), _Stat(rupees(avg, dec: false), 'Average per $unit')],
        [
          _Stat(
            peak == 0 ? '–' : rupees(peak, dec: false),
            peak == 0 ? 'Biggest $unit' : 'Biggest · ${_bucketName(buckets[peakAt], unit)}',
          ),
          _Stat(
            change == null ? '–' : '${change >= 0 ? '↑' : '↓'} ${change.abs().round()}%',
            monthly ? 'vs the same days last month' : 'vs the $days days before',
            color: change == null ? null : (change > 0 ? hc.up : hc.down),
          ),
        ],
      ])
        Row(
          spacing: 16,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final s in pair) Expanded(child: s)],
        ),
    ];
  }

  String _bucketName((DateTime, DateTime, String) b, String unit) => switch (unit) {
    'day' => dowDayMon(b.$1),
    'week' => 'week of ${dayMon(b.$1)}',
    _ => monthName(b.$1),
  };

  /// Money in and out over the last 12 months, whatever the date filter.
  List<Widget> _monthly(BuildContext context, Ledger s, DateTime now) {
    final hc = context.hc;
    final months = [for (var i = 11; i >= 0; i--) DateTime(now.year, now.month - i)];
    final all = s.transactions.between(months.first, nextMonth(now)).where(_keep).toList();
    final sums = [
      for (final m in months) Summary(all.where((t) => !t.when.isBefore(m) && t.when.isBefore(nextMonth(m))), s.transactions.txn),
    ];
    final out = [for (final x in sums) x.spent], inn = [for (final x in sums) x.inflow];
    if (all.isEmpty) return [const EmptyState(title: 'Nothing here', text: 'Nothing matches these filters.')];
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
    return [
      const SizedBox(height: 18),
      Eyebrow('Money in and out · last 12 months'),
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
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: hc.line)),
          ),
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
      Note('The date filter doesn’t apply here; the others do.', padding: const EdgeInsets.only(top: 10), faint: true),
    ];
  }

  List<Bar> _bars(Summary sum) => [...sum.byCat, ?sum.unc]..sort((a, b) => b.paise - a.paise);

  String _pct(int p, int of) => of == 0 ? '' : '${(p * 100 / of).round()}%';

  List<Widget> _pie(BuildContext context, Summary sum) {
    final hc = context.hc, bars = _bars(sum);
    final total = bars.fold(0, (x, b) => x + b.paise);
    return [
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
                _inr(sum.spent),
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
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: hc.line)),
          ),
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
                  _inr(b.paise),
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
    ];
  }

  List<Widget> _catBars(BuildContext context, Summary sum) {
    final bars = _bars(sum);
    final max = bars.isEmpty ? 0 : bars.first.paise;
    return [
      const SizedBox(height: 6),
      for (final b in bars)
        CatBar(
          b,
          of: max,
          share: _pct(b.paise, sum.spent),
          onTap: () => setState(() {
            _cats = {b.cat?.key ?? uncKey};
            _view = AnalyseView.list;
          }),
        ),
    ];
  }

  List<Widget> _accounts(BuildContext context, Ledger s, List<Txn> rows) {
    final hc = context.hc;
    final by = <String, List<Txn>>{};
    for (final t in rows) {
      by.putIfAbsent(t.acct.isEmpty ? 'Unknown account' : t.acct, () => []).add(t);
    }
    final list = [
      for (final MapEntry(key: a, value: ts) in by.entries) (a, Summary(ts, s.transactions.txn).spent, ts.where(_spendRow).length),
    ]..sort((a, b) => b.$2 - a.$2);
    final max = list.fold(1, (m, a) => math.max(m, a.$2));
    return [
      const SizedBox(height: 18),
      const Eyebrow('Spend by account'),
      const SizedBox(height: 4),
      for (final (a, spent, n) in list)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Column(
            spacing: 8,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      a,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: hc.ink),
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: _inr(spent)),
                        TextSpan(
                          text: ' · $n×',
                          style: T.s.copyWith(color: hc.faint),
                        ),
                      ],
                    ),
                    style: T.num.copyWith(fontSize: 14, color: hc.ink),
                  ),
                ],
              ),
              Track(spent / max, height: 8),
            ],
          ),
        ),
    ];
  }

  static bool _spendRow(Txn t) => (t.status == TxnStatus.needs || t.status == TxnStatus.filed) && !t.reimb;

  // -------------------------------------------------------------------------
  // Filter sheets

  Future<void> _sheet(String k) => showHSheet<void>(
    context,
    (c) => StatefulBuilder(
      builder: (c, set) {
        void up(VoidCallback f) {
          setState(f);
          set(() {});
        }

        return _filterSheet(c, k, up);
      },
    ),
  );

  Widget _filterSheet(BuildContext c, String k, void Function(VoidCallback) up) {
    final hc = c.hc, s = c.ledger, now = s.now();
    final (from, to) = _span(now);
    final inSpan = s.transactions.between(from, to);
    final count = inSpan.where(_keep).length;
    int n(bool Function(Txn) f) => inSpan.where(f).length;

    final (String title, String hint, List<Widget> opts, Widget? extra, VoidCallback clear) = switch (k) {
      'date' => (
        'Date',
        _date == _Date.custom ? _calHint() : '',
        [
          for (final (i, MapEntry(key: d, value: l)) in _dates.entries.indexed)
            Opt(
              l,
              on: _date == d,
              radio: true,
              last: i == _dates.length - 1,
              onTap: () => up(() {
                _date = d;
                if (d == _Date.custom && _from == null) {
                  _from = monthStart(now);
                  _to = dayStart(now);
                  _calMonth = monthStart(now);
                }
              }),
            ),
        ],
        _date == _Date.custom ? _calendar(c, now, up) : null,
        () => up(() {
          _date = _Date.month;
          _from = _to = null;
        }),
      ),
      'cat' => (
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
              on: _cats.contains(key),
              count: '${n((t) => _catKeys(t).contains(key))}',
              last: i == cats.length + 1,
              onTap: () => up(() => _cats.remove(key) || _cats.add(key)),
            ),
        ],
        null,
        () => up(() => _cats = {}),
      ),
      'tags' => (
        'Tags',
        'pick any',
        [
          if (s.transactions.tagsInUse.isEmpty)
            Note('No tags yet. Add them on a payment.', padding: const EdgeInsets.symmetric(vertical: 12)),
          for (final (i, tag) in s.transactions.tagsInUse.indexed)
            Opt(
              '#$tag',
              on: _tags.contains(tag),
              count: '${n((t) => t.tags.contains(tag))}',
              last: i == s.transactions.tagsInUse.length - 1,
              onTap: () => up(() => _tags.remove(tag) || _tags.add(tag)),
            ),
        ],
        null,
        () => up(_tags.clear),
      ),
      'note' => (
        'Notes',
        'search covers note text',
        [
          for (final (i, MapEntry(key: v, value: l)) in _notes.entries.indexed)
            Opt(l, on: _note == v, radio: true, last: i == _notes.length - 1, onTap: () => up(() => _note = v)),
        ],
        null,
        () => up(() => _note = _Note.any),
      ),
      'amt' => (
        'Amount',
        'per payment',
        [
          for (final (i, MapEntry(key: v, value: l)) in _amts.entries.indexed)
            Opt(l, on: _amt == v, radio: true, last: i == _amts.length - 1, onTap: () => up(() => _amt = v)),
        ],
        _amt == _Amt.custom ? _amountRange(c, up) : null,
        () => up(() {
          _amt = _Amt.any;
          _min.clear();
          _max.clear();
        }),
      ),
      _ => (
        'Account',
        'pick any',
        [
          for (final (i, a) in {...s.accounts.labels, 'Cash', 'Other account'}.indexed)
            Opt(
              a,
              on: _accts.contains(a),
              count: '${n((t) => t.acct == a)}',
              last: i == s.accounts.labels.length + 1,
              onTap: () => up(() => _accts.remove(a) || _accts.add(a)),
            ),
        ],
        null,
        () => up(_accts.clear),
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
                    child: FilledButton(onPressed: () => Navigator.pop(c), child: Text('Show $count')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _calHint() {
    final f = _from, t = _to;
    if (f == null) return 'Tap a start day';
    if (t == null || sameDay(f, t)) return 'Tap an end day, or keep one day';
    return '${_dateLabel()} · tap to start again';
  }

  /// One month of days; tap a start day, then an end day.
  Widget _calendar(BuildContext c, DateTime now, void Function(VoidCallback) up) {
    final hc = c.hc, m = _calMonth, today = dayStart(now);
    final lead = DateTime(m.year, m.month).weekday % 7; // Sunday first
    final len = DateTime(m.year, m.month + 1, 0).day;
    final f = _from, t = _to ?? _from;
    final lo = f == null ? null : (t!.isBefore(f) ? t : f), hi = f == null ? null : (t!.isBefore(f) ? f : t);
    void pick(DateTime d) => up(() {
      if (_from == null || (_to != null && !sameDay(_from!, _to!))) {
        _from = _to = d;
      } else if (d.isBefore(_from!)) {
        _to = _from;
        _from = d;
      } else {
        _to = d;
      }
    });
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
          onTap: fut ? null : () => pick(d),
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
              onPressed: () => up(() => _calMonth = DateTime(m.year, m.month - 1)),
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
              onPressed: m.isBefore(latest) ? () => up(() => _calMonth = DateTime(m.year, m.month + 1)) : null,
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

  /// Min and max boxes, a bar for the range, and quick picks.
  Widget _amountRange(BuildContext c, void Function(VoidCallback) up) {
    final hc = c.hc;
    final (lo, hi) = _bounds;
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
                onChanged: (_) => up(() {}),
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
            for (final l in [_whole(0), _whole(1000), '${_whole(2000)}+'])
              Text(l, style: T.s.merge(T.num).copyWith(color: hc.faint)),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (l, h, label) in [
              ('0', '250', '${_whole(0)}–250'),
              ('250', '1000', '${_whole(250)}–1,000'),
              ('1000', '', '${_whole(1000)}+'),
            ])
              HChip(
                label,
                kind: _min.text == l && _max.text == h ? ChipKind.sel : ChipKind.plain,
                onTap: () => up(() {
                  _min.text = l;
                  _max.text = h;
                }),
              ),
          ],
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
