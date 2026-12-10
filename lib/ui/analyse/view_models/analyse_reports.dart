// What the chart views of Analyse show, worked out from the filtered payments.

/// The bar width of the Daily view: a day, a week or a month.
enum BucketUnit { day, week, month }

/// Spend per [unit] over the date range, its average, and how it compares
/// with the span before.
class DailyReport {
  const DailyReport({
    required this.unit,
    required this.bars,
    required this.hi,
    required this.avg,
    required this.spent,
    required this.peak,
    required this.peakStart,
    required this.days,
    required this.change,
    required this.vsLastMonth,
  });

  final BucketUnit unit;

  /// (label, paise) per bar.
  final List<(String, int)> bars;

  /// The bar for "now", if one is.
  final int? hi;

  /// Average per [unit] up to now, the total, and the biggest bar.
  final int avg, spent, peak;

  /// Where the biggest bar starts; null with no bars.
  final DateTime? peakStart;

  /// How long the range is.
  final int days;

  /// Percent against the span before; null when that had no spend.
  final double? change;

  /// The span before is the same days of last month (else the [days] before).
  final bool vsLastMonth;
}

/// Money in and out over the last 12 months, whatever the date filter.
class MonthlyReport {
  const MonthlyReport({required this.months, required this.out, required this.inn, required this.isEmpty});
  final List<DateTime> months;
  final List<int> out, inn;

  /// Nothing in those 12 months matches the other filters.
  final bool isEmpty;
}

/// Spend through one account, and how many payments.
typedef AccountSpend = ({String name, int spent, int count});
