// What Analyse is filtered by, and the rule for which payments that keeps.
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/utils/format.dart';

/// Category filter keys for "no category yet" and "money in".
const uncKey = '_unc', incKey = '_inc';

enum AnalyseView { list, daily, monthly, pie, categories, accounts }

enum DateFilter { month, week, today, lastMonth, year, custom }

enum AmountFilter { any, low, mid, high, custom }

enum NoteFilter { any, has, none }

/// The chips under the search box, each opening a sheet.
enum FilterKind { date, cat, tags, note, amount, account }

/// The category filter keys a payment answers to.
Set<String> catKeys(Txn t) => switch (t.status) {
  TxnStatus.filed => {?t.cat?.key, for (final (c, _) in t.splits) c.key},
  TxnStatus.needs => {uncKey},
  TxnStatus.credit => {incKey},
  _ => const {},
};

const _unset = Object();

/// The filters and the view: everything the user has chosen on Analyse.
/// Immutable; the cubit swaps in a changed copy.
class AnalyseFilters {
  const AnalyseFilters({
    required this.calMonth,
    this.view = AnalyseView.list,
    this.query = '',
    this.date = DateFilter.month,
    this.from,
    this.to,
    this.cats = const {},
    this.tags = const {},
    this.accounts = const {},
    this.note = NoteFilter.any,
    this.amount = AmountFilter.any,
    this.minText = '',
    this.maxText = '',
  });

  final AnalyseView view;
  final String query;
  final DateFilter date;

  /// A custom range, both days included.
  final DateTime? from, to;

  /// The month the range calendar shows.
  final DateTime calMonth;
  final Set<String> cats, tags, accounts;
  final NoteFilter note;
  final AmountFilter amount;

  /// A custom amount range, as typed.
  final String minText, maxText;

  static const dateNames = {
    DateFilter.month: 'This month',
    DateFilter.week: 'Last 7 days',
    DateFilter.today: 'Today',
    DateFilter.lastMonth: 'Last month',
    DateFilter.year: 'This year',
    DateFilter.custom: 'Custom range',
  };

  // A getter: the labels carry the chosen currency.
  static Map<AmountFilter, String> get amountNames => {
    AmountFilter.any: 'Any amount',
    AmountFilter.low: 'Under ${whole(250)}',
    AmountFilter.mid: '${whole(250)} – ${whole(1000)}',
    AmountFilter.high: 'Over ${whole(1000)}',
    AmountFilter.custom: 'Custom range',
  };

  static const noteNames = {NoteFilter.any: 'Any', NoteFilter.has: 'Has a note', NoteFilter.none: 'No note'};

  AnalyseFilters copyWith({
    AnalyseView? view,
    String? query,
    DateFilter? date,
    Object? from = _unset,
    Object? to = _unset,
    DateTime? calMonth,
    Set<String>? cats,
    Set<String>? tags,
    Set<String>? accounts,
    NoteFilter? note,
    AmountFilter? amount,
    String? minText,
    String? maxText,
  }) => AnalyseFilters(
    view: view ?? this.view,
    query: query ?? this.query,
    date: date ?? this.date,
    from: identical(from, _unset) ? this.from : from as DateTime?,
    to: identical(to, _unset) ? this.to : to as DateTime?,
    calMonth: calMonth ?? this.calMonth,
    cats: cats ?? this.cats,
    tags: tags ?? this.tags,
    accounts: accounts ?? this.accounts,
    note: note ?? this.note,
    amount: amount ?? this.amount,
    minText: minText ?? this.minText,
    maxText: maxText ?? this.maxText,
  );

  /// Everything off; the view and the calendar's month stay.
  AnalyseFilters cleared() => AnalyseFilters(calMonth: calMonth, view: view);

  /// [from, to) for the date filter.
  (DateTime, DateTime) span(DateTime now) {
    final d = dayStart(now), y = now.year, m = now.month;
    return switch (date) {
      DateFilter.month => (DateTime(y, m), DateTime(y, m + 1)),
      DateFilter.week => (DateTime(y, m, d.day - 6), DateTime(y, m, d.day + 1)),
      DateFilter.today => (d, DateTime(y, m, d.day + 1)),
      DateFilter.lastMonth => (DateTime(y, m - 1), DateTime(y, m)),
      DateFilter.year => (DateTime(y), DateTime(y + 1)),
      DateFilter.custom => (
        from ?? DateTime(y, m),
        to == null ? DateTime(y, m + 1) : DateTime(to!.year, to!.month, to!.day + 1),
      ),
    };
  }

  String get dateLabel {
    if (date != DateFilter.custom) return dateNames[date]!;
    final f = from, t = to;
    if (f == null) return 'Custom range';
    if (t == null || sameDay(f, t)) return dayMon(f);
    return f.month == t.month && f.year == t.year ? '${f.day} – ${dayMon(t)}' : '${dayMon(f)} – ${dayMon(t)}';
  }

  /// What the range calendar tells you to do next.
  String get calendarHint {
    final f = from, t = to;
    if (f == null) return 'Tap a start day';
    if (t == null || sameDay(f, t)) return 'Tap an end day, or keep one day';
    return '$dateLabel · tap to start again';
  }

  (double?, double?) get bounds => (double.tryParse(minText), double.tryParse(maxText));

  String get amountLabel {
    if (amount != AmountFilter.custom) return amountNames[amount]!;
    final (lo, hi) = bounds;
    if (lo != null && hi != null) return '${whole(lo.round())} – ${whole(hi.round())}';
    if (lo != null) return '${whole(lo.round())} or more';
    if (hi != null) return 'Up to ${whole(hi.round())}';
    return 'Custom range';
  }

  bool amountOk(int paise) {
    final r = paise / 100;
    final (lo, hi) = bounds;
    return switch (amount) {
      AmountFilter.any => true,
      AmountFilter.low => r < 250,
      AmountFilter.mid => r >= 250 && r <= 1000,
      AmountFilter.high => r > 1000,
      AmountFilter.custom => (lo == null || r >= lo) && (hi == null || r <= hi),
    };
  }

  /// Every filter but the date.
  bool keep(Txn t) {
    final q = query.trim().toLowerCase();
    return amountOk(t.paise) &&
        switch (note) {
          NoteFilter.any => true,
          NoteFilter.has => t.note.isNotEmpty,
          NoteFilter.none => t.note.isEmpty,
        } &&
        (cats.isEmpty || catKeys(t).any(cats.contains)) &&
        (accounts.isEmpty || accounts.contains(t.acct)) &&
        (tags.isEmpty || t.tags.any(tags.contains)) &&
        (q.isEmpty ||
            [t.name, t.vpa, t.ref, t.note, t.cat?.full ?? '', ...t.tags].any((s) => s.toLowerCase().contains(q)));
  }

  bool get anyOn =>
      date != DateFilter.month ||
      cats.isNotEmpty ||
      tags.isNotEmpty ||
      note != NoteFilter.any ||
      amount != AmountFilter.any ||
      accounts.isNotEmpty ||
      query.trim().isNotEmpty;

  static String catName(String k) => switch (k) {
    uncKey => 'No category',
    incKey => 'Money in',
    _ => catOf(k)?.short ?? k,
  };

  static String _multi(Set<String> on, String name, String Function(String) one) =>
      on.isEmpty ? name : (on.length == 1 ? one(on.single) : '$name · ${on.length}');

  /// The chips: what each says, and whether its filter is on.
  List<(FilterKind, String, bool)> get chips => [
    (FilterKind.date, dateLabel, date != DateFilter.month),
    (FilterKind.cat, _multi(cats, 'Category', catName), cats.isNotEmpty),
    (FilterKind.tags, _multi(tags, 'Tags', (t) => '#$t'), tags.isNotEmpty),
    (FilterKind.note, note == NoteFilter.any ? 'Notes' : noteNames[note]!, note != NoteFilter.any),
    (FilterKind.amount, amount == AmountFilter.any ? 'Amount' : amountLabel, amount != AmountFilter.any),
    (FilterKind.account, _multi(accounts, 'Account', (a) => a), accounts.isNotEmpty),
  ];
}
