// Spend totals over a set of payments.
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/txn.dart';

/// One summary row: a category (null = not categorised yet) or a payee.
typedef Bar = ({String name, Cat? cat, int paise, int n});

/// Spend in [ts]: refunds netted from the payment they refund; reimbursable,
/// own-account and duplicate rows left out. A payment under several
/// categories counts in full in each of them, and once in [spent]. [only]
/// keeps one category.
class Summary {
  Summary(Iterable<Txn> ts, Txn? Function(int id) byId, {Cat? only}) {
    final cats = <Cat?, (int, int)>{}, payees = <String, (Cat?, int, int)>{};
    var total = 0;
    // sign: 1 = a spend, -1 = a refund of one. Returns the paise counted.
    int add(Txn t, int paise, int sign) {
      final cs = t.splits.isEmpty ? [t.cat] : [for (final (c, _) in t.splits) c];
      if (only != null && !cs.contains(only)) return 0;
      for (final c in only == null ? cs : [only]) {
        final (cp, cn) = cats[c] ?? (0, 0);
        cats[c] = (cp + sign * paise, cn + (sign > 0 ? 1 : 0));
      }
      final (pc, pp, pn) = payees[t.name] ?? (null, 0, 0);
      payees[t.name] = (pc ?? only ?? cs.first, pp + sign * paise, pn + (sign > 0 ? 1 : 0));
      total += sign * paise;
      return paise;
    }

    for (final t in ts) {
      if (t.isSpend) {
        if (add(t, t.paise, 1) > 0) payments++;
      } else if (t.status == TxnStatus.credit) {
        final o = t.refundOf == null ? null : byId(t.refundOf!);
        final netted = o == null ? 0 : add(o, t.paise, -1);
        if (t.refundOf == null) {
          if (only == null) {
            inflow += t.paise;
            inCount++;
          }
        } else {
          refunds += only == null ? t.paise : netted;
        }
      }
      if (t.own && !t.inflow && only == null) own += t.paise;
    }
    // A refund never takes a category below zero.
    byCat = [
      for (final MapEntry(key: c, value: (p, n)) in cats.entries)
        if (c != null && p > 0) (name: c.full, cat: c, paise: p, n: n),
    ]..sort((a, b) => b.paise - a.paise);
    final (up, un) = cats[null] ?? (0, 0);
    unc = up > 0 ? (name: 'Not categorised', cat: null, paise: up, n: un) : null;
    this.payees = [
      for (final MapEntry(key: name, value: (c, p, n)) in payees.entries)
        if (p > 0) (name: name, cat: c, paise: p, n: n),
    ]..sort((a, b) => b.paise - a.paise);
    spent = total > 0 ? total : 0;
  }

  /// Categorised spend and payees, biggest first.
  late final List<Bar> byCat, payees;
  late final Bar? unc;

  /// Every category and "not categorised", biggest first.
  List<Bar> get bars => [...byCat, ?unc]..sort((a, b) => b.paise - a.paise);
  late final int spent;
  int payments = 0, inflow = 0, inCount = 0, own = 0, refunds = 0;
}
