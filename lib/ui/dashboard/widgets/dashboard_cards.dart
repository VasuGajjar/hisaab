// The dashboard's cards: the month's totals, what's waiting, and the notes
// shown while SMS is off or nothing has come in yet.
import 'package:flutter/material.dart';
import 'package:tracker/data/models/summary.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/money.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/utils/format.dart';

/// Expense | Income for the month, on two cards.
class MonthTotals extends StatelessWidget {
  const MonthTotals(this.sum, {super.key});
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
class WaitingBar extends StatelessWidget {
  const WaitingBar(this.queue, this.pending, {super.key, required this.onTap});
  final List<Txn> queue;

  /// How much they come to.
  final int pending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, n = queue.length;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: hc.warn,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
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
class SmsOffBanner extends StatelessWidget {
  const SmsOffBanner({super.key, required this.lastCapture, required this.onTurnOn});

  /// When the last payment was captured, if one ever was.
  final DateTime? lastCapture;
  final VoidCallback onTurnOn;

  @override
  Widget build(BuildContext context) {
    final last = lastCapture;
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
class WaitingForFirst extends StatelessWidget {
  const WaitingForFirst({super.key, required this.accounts, required this.reminderOn, required this.reminderAt});

  final List<String> accounts;
  final bool reminderOn;
  final TimeOfDay reminderAt;

  @override
  Widget build(BuildContext context) {
    final at = reminderAt;
    return Column(
      children: [
        const EmptyState(
          title: 'Waiting for your first UPI payment',
          text:
              "Pay anyone from any UPI app. It shows up here, and as a notification, within seconds of the bank's SMS.",
        ),
        CardGroup([
          Li(
            title: accounts.isEmpty
                ? 'Watching for bank SMS'
                : 'Watching ${accounts.length} account${accounts.length == 1 ? '' : 's'}',
            sub: accounts.isEmpty ? 'Any bank on the list is picked up' : accounts.join(' · '),
          ),
          Li(
            title: reminderOn ? 'Check-in at ${hm12(at.hour, at.minute)}' : 'Daily check-in is off',
            sub: 'Daily, change in Settings',
          ),
          const Li(title: 'On this phone only', sub: 'No account, no internet permission'),
        ]),
      ],
    );
  }
}
