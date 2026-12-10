// Home: this month's money out and in, then two tabs: the payments day by
// day, and where the money went. Search, filters and every chart live in
// Analyse.
import 'package:flutter/material.dart';

import 'package:tracker/data/models/summary.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/utils/format.dart';
import 'package:tracker/config/dependencies.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/controls.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/money.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/ui/core/ui/txn_list.dart';
import 'package:tracker/screens/analyse.dart';
import 'package:tracker/screens/entry.dart';
import 'package:tracker/routing/routes.dart';

String _amt(int p) => rupees(p, dec: p % 100 != 0);

/// Spend counted for a day's heading: what Summary counts as a spend.
bool _spend(Txn t) => (t.status == TxnStatus.needs || t.status == TxnStatus.filed) && !t.reimb;

/// "Today", "Yesterday", else "Fri 06 Nov".
String dayName(DateTime d, DateTime now) => switch ((dayStart(now).difference(dayStart(d)).inHours / 24).round()) {
  0 => 'Today',
  1 => 'Yesterday',
  _ => d.year == now.year ? dowDayMon(d) : '${dowDayMon(d)} ${d.year}',
};

/// Payments grouped by day, newest first, each day under its heading.
List<Widget> dayGroups(BuildContext context, List<Txn> rows, DateTime now, {bool detail = false}) {
  final days = <DateTime, List<Txn>>{};
  for (final t in rows) {
    days.putIfAbsent(dayStart(t.when), () => []).add(t);
  }
  return [
    for (final MapEntry(key: day, value: ts) in days.entries) ...[
      DayHeader(dayName(day, now), dayTotal(ts)),
      for (final t in ts) TxnTile(t, detail: detail, onTap: () => openTxn(context, t)),
    ],
  ];
}

/// "₹1,326.40", or "+₹1,200" for a day with only money in.
String dayTotal(List<Txn> ts) {
  var out = 0, inn = 0;
  for (final t in ts) {
    if (t.status == TxnStatus.credit) {
      inn += t.paise;
    } else if (_spend(t)) {
      out += t.paise;
    }
  }
  return out == 0 && inn > 0 ? '+${_amt(inn)}' : _amt(out);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  Future<void> _turnOn() async {
    final capture = context.ledger.capture;
    if (!await capture.enableSms() && mounted) {
      toast(context, 'Allow SMS for Hisaab in Android settings, then tap Turn on again.');
    }
  }

  void _go(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, s = context.ledger, now = s.now();
    final rows = s.transactions.between(monthStart(now), nextMonth(now));
    final sum = Summary(rows, s.transactions.txn), queue = s.transactions.queue();
    final empty = s.transactions.isEmpty;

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
                  onPressed: () => _go(const AnalyseScreen()),
                ),
                IBtn(icon: Icons.tune_rounded, tooltip: 'Settings', onPressed: () => go(context, Routes.settings())),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Duo(sum),
                  if (queue.isNotEmpty) _Waiting(queue),
                  const SizedBox(height: 14),
                  TextTabs(tabs: const ['Activity', 'Categories'], index: _tab, onTap: (i) => setState(() => _tab = i)),
                ],
              ),
            ),
            Expanded(
              // A sideways fling switches tab, sliding like a tap on it does.
              // ponytail: flips on release, doesn't follow the finger; a
              // PageView per tab would, at the cost of two scroll positions.
              child: GestureDetector(
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  final to = (_tab + (v < 0 ? 1 : -1)).clamp(0, 1);
                  if (v.abs() > 250 && to != _tab) setState(() => _tab = to);
                },
                child: ListView(
                  padding: EdgeInsets.fromLTRB(24, 0, 24, 104 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    if (!s.settings.smsOn)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: _SmsOff(onTurnOn: _turnOn),
                      ),
                    TabSwitch(
                      index: _tab,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _tab == 0
                            ? [
                                if (empty && s.settings.smsOn)
                                  const _Waiting4First()
                                else if (rows.isEmpty)
                                  EmptyState(
                                    title: 'Nothing yet this month',
                                    text: 'Payments from ${monthName(now)} show up here.',
                                  )
                                else
                                  ...dayGroups(context, rows, now),
                              ]
                            : _cats(context, sum),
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
  }

  /// Every category this month, biggest first, with its share as a bar.
  List<Widget> _cats(BuildContext context, Summary sum) {
    final hc = context.hc;
    final bars = [...sum.byCat, ?sum.unc]..sort((a, b) => b.paise - a.paise);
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
          onTap: () => _go(AnalyseScreen(cats: {b.cat?.key ?? uncKey}, view: AnalyseView.list)),
        ),
      if (notCounted.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text('Not counted: ${notCounted.join(' · ')}.', style: T.s.copyWith(color: hc.faint)),
        ),
    ];
  }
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
                    _amt(b.paise),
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

/// Expense | Income for the month, on two cards.
class _Duo extends StatelessWidget {
  const _Duo(this.sum);
  final Summary sum;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    Widget card(String label, int paise, String semantic, {Color? color}) => Expanded(
      child: Semantics(
        container: true,
        label: semantic,
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(color: hc.card, borderRadius: BorderRadius.circular(18)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Eyebrow(label),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AmountText(paise, size: AmtSize.ml, color: color),
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      spacing: 12,
      children: [
        card('Expense', sum.spent, 'Expense ${rupees(sum.spent)}, ${sum.payments} payments'),
        card('Income', sum.inflow, 'Income ${rupees(sum.inflow)}', color: sum.inflow > 0 ? hc.down : null),
      ],
    );
  }
}

/// What's waiting on you, and the way to it.
class _Waiting extends StatelessWidget {
  const _Waiting(this.queue);
  final List<Txn> queue;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, n = queue.length;
    final pending = queue.fold(0, (sum, t) => sum + t.paise);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: hc.warn,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openQueue(context),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.only(left: 14, right: 8),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Text(
                      '$n need${n == 1 ? 's' : ''} details · ${rupees(pending, dec: false)}',
                      style: T.l.merge(T.num).copyWith(color: hc.onWarn),
                    ),
                  ),
                  Text(
                    'Review',
                    style: T.l.copyWith(fontWeight: FontWeight.w600, color: hc.onWarn),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: hc.onWarn),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// SMS access is off: say so. The list still shows what was captured before.
class _SmsOff extends StatelessWidget {
  const _SmsOff({required this.onTurnOn});
  final VoidCallback onTurnOn;

  @override
  Widget build(BuildContext context) {
    final s = context.ledger, last = s.transactions.lastCapture;
    return HBanner(
      tone: BannerTone.err,
      icon: Icons.sms_failed_outlined,
      title: 'SMS access is off',
      text:
          "New UPI payments aren't captured; add spends with +."
          '${last == null ? '' : ' Last capture: ${dowDayMon(last)}, ${time12(last)}.'}',
      actions: [
        (
          'Why we need it',
          () => toast(context, 'Bank SMS is how Hisaab sees UPI payments. It never leaves this phone.'),
        ),
        ('Turn on', onTurnOn),
      ],
    );
  }
}

/// Onboarded, SMS on, nothing captured yet.
class _Waiting4First extends StatelessWidget {
  const _Waiting4First();

  @override
  Widget build(BuildContext context) {
    final s = context.ledger, accounts = s.accounts.labels, at = s.settings.reminderAt;
    return Column(
      children: [
        const EmptyState(
          title: 'Waiting for your first UPI payment',
          text:
              "Pay anyone from any UPI app. It shows up here, and as a notification, within seconds of the bank's SMS.",
        ),
        HCard(
          child: Column(
            children: [
              Li(
                title: accounts.isEmpty
                    ? 'Watching for bank SMS'
                    : 'Watching ${accounts.length} account${accounts.length == 1 ? '' : 's'}',
                sub: accounts.isEmpty ? 'Any bank on the list is picked up' : accounts.join(' · '),
              ),
              const LiDivider(),
              Li(
                title: s.settings.reminderOn
                    ? 'Check-in at ${time12(DateTime(2026, 1, 1, at.hour, at.minute))}'
                    : 'Daily check-in is off',
                sub: 'Daily, change in Settings',
              ),
              const LiDivider(),
              const Li(title: 'On this phone only', sub: 'No account, no internet permission'),
            ],
          ),
        ),
      ],
    );
  }
}
