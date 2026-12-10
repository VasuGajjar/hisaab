// One payment row and the day heading over a group of them.

import 'package:flutter/material.dart';
import 'package:tracker/data/models/summary.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/money.dart';
import 'package:tracker/utils/format.dart';

/// The colour a payment's dot takes: its category, green for money in,
/// faint while it waits on you or isn't counted.
Color txnColor(BuildContext context, Txn t) => switch (t.status) {
  TxnStatus.filed => (t.splits.isEmpty ? t.cat : t.splits.first.$1)?.of(context) ?? context.hc.faint,
  TxnStatus.credit => context.hc.down,
  _ => context.hc.faint,
};

/// What a payment is, in a word or two: "Food", "Needs a category", "Refund".
String txnKind(Txn t) => switch (t.status) {
  TxnStatus.needs => 'Needs a category',
  TxnStatus.dup => 'Duplicate?',
  TxnStatus.unread => "Couldn't read",
  TxnStatus.ignored => t.own ? 'Own account' : 'Not counted',
  TxnStatus.credit =>
    t.refundOf != null
        ? 'Refund'
        : switch (t.creditKind) {
            'income' => 'Income',
            'moneyBack' => 'Money back',
            'refund' => 'Refund',
            _ => 'Money in',
          },
  TxnStatus.filed =>
    t.cat == null ? 'Filed' : (t.splits.length < 2 ? t.cat!.short : '${t.cat!.short} +${t.splits.length - 1}'),
};


/// One payment: dot, payee, what · when · where, amount. [dated]: the day,
/// not just the time. [detail]: tags and the note too.
class TxnTile extends StatelessWidget {
  const TxnTile(this.t, {super.key, this.dated = false, this.detail = false, this.onTap});

  final Txn t;
  final bool dated, detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final ignored = t.status == TxnStatus.ignored;
    final when = dated ? dowDayMon(t.when) : time12(t.when);
    final rest = [
      when,
      if (t.acct.isNotEmpty) t.acct,
      if (t.reimb) 'reimbursable',
      if (detail) ...t.tags.map((g) => '#$g'),
      if (detail && t.note.isNotEmpty) '“${t.note}”',
    ];
    return Pressable(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            spacing: 12,
            children: [
              Dot(txnColor(context, t)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 1,
                  children: [
                    Text(
                      t.name.isEmpty ? 'Unknown payee' : t.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        height: 20 / 15,
                        fontWeight: FontWeight.w500,
                        color: ignored ? hc.muted : hc.ink,
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: txnKind(t),
                            style: t.waits ? TextStyle(color: hc.onWarn, fontWeight: FontWeight.w500) : null,
                          ),
                          TextSpan(text: ' · ${rest.join(' · ')}'),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.s.copyWith(color: hc.muted),
                    ),
                  ],
                ),
              ),
              Text(
                '${t.inflow && t.status != TxnStatus.unread ? '+' : ''}${rupees(t.paise)}',
                style: T.num.copyWith(
                  fontSize: 15,
                  height: 20 / 15,
                  fontWeight: FontWeight.w500,
                  color: ignored ? hc.faint : (t.inflow && t.status == TxnStatus.credit ? hc.down : hc.ink),
                  decoration: ignored ? TextDecoration.lineThrough : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A day's heading over its payments: "Today", and its total.
class DayHeader extends StatelessWidget {
  const DayHeader(this.left, this.right, {super.key});
  final String left, right;

  @override
  Widget build(BuildContext context) {
    final muted = context.hc.muted;
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Text(
              left,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.s.copyWith(color: muted),
            ),
          ),
          Text(right, style: T.monoS.copyWith(color: muted)),
        ],
      ),
    );
  }
}

/// Payments grouped by day, newest first, each day under its heading; [onTap] opens one.
List<Widget> dayGroups(List<Txn> rows, DateTime now, {bool detail = false, required void Function(Txn) onTap}) {
  final days = <DateTime, List<Txn>>{};
  for (final t in rows) {
    days.putIfAbsent(dayStart(t.when), () => []).add(t);
  }
  return [
    for (final MapEntry(key: day, value: ts) in days.entries) ...[
      DayHeader(dayName(day, now), dayTotal(ts)),
      for (final t in ts) TxnTile(t, detail: detail, onTap: () => onTap(t)),
    ],
  ];
}

/// "₹1,326.40", or "+₹1,200" for a day with only money in.
String dayTotal(List<Txn> ts) {
  var out = 0, inn = 0;
  for (final t in ts) {
    if (t.status == TxnStatus.credit) {
      inn += t.paise;
    } else if (t.isSpend) {
      out += t.paise;
    }
  }
  return out == 0 && inn > 0 ? '+${amt(inn)}' : amt(out);
}

/// One category's row: dot, name, count, amount, and its share as a bar.
class CatBar extends StatelessWidget {
  const CatBar(this.b, {super.key, required this.of, this.share, this.onTap});
  final Bar b;
  final int of;

  /// "29%", where a share of the total is shown too.
  final String? share;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, color = b.cat?.of(context) ?? hc.faint;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: hc.line)),
        ),
        child: Column(
          spacing: 8,
          children: [
            Row(
              spacing: 12,
              children: [
                Dot(color),
                Expanded(
                  child: Text(
                    b.cat?.full ?? 'No category yet',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, color: hc.ink),
                  ),
                ),
                Text(share ?? '${b.n}×', style: T.s.copyWith(color: hc.faint)),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 72),
                  child: Text(
                    amt(b.paise),
                    textAlign: TextAlign.end,
                    style: T.num.copyWith(fontSize: 15, fontWeight: FontWeight.w500, color: hc.ink),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 20),
              child: Track(of == 0 ? 0 : b.paise / of, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

