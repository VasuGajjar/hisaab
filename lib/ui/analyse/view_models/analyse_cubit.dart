// Analyse: search, filters and every chart. The filters narrow the payments;
// the view shows them as a list, spend per day, money in and out by month, a
// category pie, category bars, or spend by account.
import 'dart:math' as math;

import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/summary.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/data/repositories/account_repository.dart';
import 'package:tracker/data/repositories/transaction_repository.dart';
import 'package:tracker/ui/analyse/view_models/analyse_filters.dart';
import 'package:tracker/ui/analyse/view_models/analyse_reports.dart';
import 'package:tracker/utils/format.dart';
import 'package:tracker/utils/ledger_cubit.dart';

class AnalyseState {
  const AnalyseState({
    required this.filters,
    required this.now,
    required this.inSpan,
    required this.rows,
    required this.summary,
  });

  final AnalyseFilters filters;
  final DateTime now;

  /// Every payment in the date range, before the other filters.
  final List<Txn> inSpan;

  /// The ones every filter keeps, newest first, and what they add up to.
  final List<Txn> rows;
  final Summary summary;

  /// [from, to) of the date filter.
  (DateTime, DateTime) get span => filters.span(now);

  /// How many payments in the date range [f] is true of: the counts in the filter sheets.
  int countInSpan(bool Function(Txn) f) => inSpan.where(f).length;

  /// Nothing to show in the current view: Monthly reaches past the date
  /// filter, the spend views need a spend.
  bool get isEmpty => switch (filters.view) {
    AnalyseView.monthly => false,
    AnalyseView.list || AnalyseView.daily => rows.isEmpty,
    _ => summary.spent == 0,
  };
}

class AnalyseCubit extends LedgerCubit<AnalyseState> {
  /// [cats]: category keys ([uncKey] and [incKey] too) to start filtered to.
  AnalyseCubit(this._transactions, this._accounts, {Set<String> cats = const {}, AnalyseView view = AnalyseView.list})
    : super(
        _derive(_transactions, AnalyseFilters(calMonth: monthStart(_transactions.now()), cats: {...cats}, view: view)),
        _transactions.changes,
      );

  final TransactionRepository _transactions;
  final AccountRepository _accounts;

  static AnalyseState _derive(TransactionRepository t, AnalyseFilters f) {
    final now = t.now();
    final (from, to) = f.span(now);
    final inSpan = t.between(from, to);
    final rows = inSpan.where(f.keep).toList();
    return AnalyseState(filters: f, now: now, inSpan: inSpan, rows: rows, summary: Summary(rows, t.txn));
  }

  @override
  void reload() => emit(_derive(_transactions, state.filters));

  void _set(AnalyseFilters f) => emit(_derive(_transactions, f));

  AnalyseFilters get _f => state.filters;

  // -------------------------------------------------------------------------
  // What the user chooses

  void setView(AnalyseView v) => _set(_f.copyWith(view: v));
  void setQuery(String q) => _set(_f.copyWith(query: q));
  void clearAll() => _set(_f.cleared());

  /// Filters to one category and shows the list.
  void showCategory(String key) => _set(_f.copyWith(cats: {key}, view: AnalyseView.list));

  void toggleCategory(String key) => _set(_f.copyWith(cats: _toggled(_f.cats, key)));
  void clearCategories() => _set(_f.copyWith(cats: {}));
  void toggleTag(String tag) => _set(_f.copyWith(tags: _toggled(_f.tags, tag)));
  void clearTags() => _set(_f.copyWith(tags: {}));
  void toggleAccount(String a) => _set(_f.copyWith(accounts: _toggled(_f.accounts, a)));
  void clearAccounts() => _set(_f.copyWith(accounts: {}));
  void setNote(NoteFilter n) => _set(_f.copyWith(note: n));

  static Set<String> _toggled(Set<String> on, String k) => on.contains(k) ? ({...on}..remove(k)) : {...on, k};

  void setDate(DateFilter d) {
    final first = d == DateFilter.custom && _f.from == null;
    _set(
      first
          ? _f.copyWith(date: d, from: monthStart(state.now), to: dayStart(state.now), calMonth: monthStart(state.now))
          : _f.copyWith(date: d),
    );
  }

  void clearDate() => _set(_f.copyWith(date: DateFilter.month, from: null, to: null));

  /// A tap on the range calendar: a start day, then an end day.
  void pickDay(DateTime d) {
    final f = _f.from, t = _f.to;
    if (f == null || (t != null && !sameDay(f, t))) {
      _set(_f.copyWith(from: d, to: d));
    } else if (d.isBefore(f)) {
      _set(_f.copyWith(from: d, to: f));
    } else {
      _set(_f.copyWith(to: d));
    }
  }

  void moveCalendar(int months) => _set(_f.copyWith(calMonth: DateTime(_f.calMonth.year, _f.calMonth.month + months)));

  void setAmount(AmountFilter a) => _set(_f.copyWith(amount: a));

  /// A custom amount range, as typed.
  void setBounds(String min, String max) => _set(_f.copyWith(minText: min, maxText: max));

  void clearAmount() => _set(_f.copyWith(amount: AmountFilter.any, minText: '', maxText: ''));

  /// Your categories in your order, for the Category sheet.
  List<Cat> get categories => cats;

  /// Every tag in use, for the Tags sheet.
  List<String> get tagsInUse => _transactions.tagsInUse;

  /// Where a payment can be from, for the Account sheet.
  List<String> get accountChoices => {..._accounts.labels, 'Cash', 'Other account'}.toList();

  // -------------------------------------------------------------------------
  // What the views show

  /// Spend per day (per week or month for longer spans), its average, and
  /// how it compares with the period before.
  DailyReport daily() {
    final f = _f, now = state.now, rows = state.rows;
    final (from, to) = state.span;
    final today = dayStart(now);
    final end = to.isAfter(today) ? DateTime(today.year, today.month, today.day + 1) : to;
    final days = math.max(1, (end.difference(from).inHours / 24).round());
    final unit = days <= 31 ? BucketUnit.day : (days <= 124 ? BucketUnit.week : BucketUnit.month);
    final buckets = <(DateTime, DateTime, String)>[];
    if (unit == BucketUnit.month) {
      for (var m = DateTime(from.year, from.month); m.isBefore(to); m = nextMonth(m)) {
        buckets.add((m, nextMonth(m), monthShort(m)[0]));
      }
    } else {
      final step = unit == BucketUnit.day ? 1 : 7;
      for (var d = from; d.isBefore(end); d = DateTime(d.year, d.month, d.day + step)) {
        buckets.add((
          d,
          DateTime(d.year, d.month, d.day + step),
          unit == BucketUnit.day ? '${d.day}' : '${d.day}/${d.month}',
        ));
      }
    }
    final values = [
      for (final (a, b, _) in buckets)
        Summary(rows.where((t) => !t.when.isBefore(a) && t.when.isBefore(b)), _transactions.txn).spent,
    ];
    final hi = buckets.indexWhere((b) => !now.isBefore(b.$1) && now.isBefore(b.$2));
    final past = [
      for (final (i, (a, _, _)) in buckets.indexed)
        if (!a.isAfter(now)) values[i],
    ];
    final avg = past.isEmpty ? 0 : past.fold(0, (x, v) => x + v) ~/ past.length;
    final spent = state.summary.spent;
    final peak = values.isEmpty ? 0 : values.reduce(math.max);

    // The same span just before: the same days of last month for a month.
    final monthly = f.date == DateFilter.month || f.date == DateFilter.lastMonth;
    final (pFrom, pTo) = monthly
        ? (DateTime(from.year, from.month - 1, from.day), DateTime(end.year, end.month - 1, end.day))
        : (from.subtract(end.difference(from)), from);
    final before = Summary(_transactions.between(pFrom, pTo).where(f.keep), _transactions.txn).spent;
    return DailyReport(
      unit: unit,
      bars: [for (final (i, b) in buckets.indexed) (b.$3, values[i])],
      hi: hi < 0 ? null : hi,
      avg: avg,
      spent: spent,
      peak: peak,
      peakStart: values.isEmpty ? null : buckets[values.indexOf(peak)].$1,
      days: days,
      change: before == 0 ? null : (spent - before) * 100 / before,
      vsLastMonth: monthly,
    );
  }

  /// Money in and out over the last 12 months, whatever the date filter.
  MonthlyReport monthly() {
    final now = state.now;
    final months = [for (var i = 11; i >= 0; i--) DateTime(now.year, now.month - i)];
    final all = _transactions.between(months.first, nextMonth(now)).where(_f.keep).toList();
    final sums = [
      for (final m in months)
        Summary(all.where((t) => !t.when.isBefore(m) && t.when.isBefore(nextMonth(m))), _transactions.txn),
    ];
    return MonthlyReport(
      months: months,
      out: [for (final x in sums) x.spent],
      inn: [for (final x in sums) x.inflow],
      isEmpty: all.isEmpty,
    );
  }

  /// Spend by account, biggest first.
  List<AccountSpend> accounts() {
    final by = <String, List<Txn>>{};
    for (final t in state.rows) {
      by.putIfAbsent(t.acct.isEmpty ? 'Unknown account' : t.acct, () => []).add(t);
    }
    return [
      for (final MapEntry(key: a, value: ts) in by.entries)
        (name: a, spent: Summary(ts, _transactions.txn).spent, count: ts.where((t) => t.isSpend).length),
    ]..sort((a, b) => b.spent - a.spent);
  }
}
