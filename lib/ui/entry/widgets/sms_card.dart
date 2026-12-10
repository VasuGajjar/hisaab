// "Read from SMS": the bank's own words, with the facts read from them marked.
import 'package:flutter/material.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/money.dart';
import 'package:tracker/ui/core/ui/receipt.dart';
import 'package:tracker/ui/core/ui/text_input.dart';
import 'package:tracker/ui/entry/view_models/entry_cubit.dart';
import 'package:tracker/utils/format.dart';

class SmsCard extends StatelessWidget {
  const SmsCard(this.s, {super.key});
  final EntryState s;

  @override
  Widget build(BuildContext context) {
    final t = s.smsSource!, dup = s.mode == EntryMode.dup ? s.t! : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        const FieldLabel('Read from SMS'),
        Receipt(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              ReceiptHead(
                '${t.sender} · ${dayMon(t.when)}, ${time12(t.when)}',
                trailing: Text(
                  t.status == TxnStatus.unread ? 'unclear' : 'auto-filled',
                  style: T.s.copyWith(color: context.hc.muted),
                ),
              ),
              RawSms(t.raw),
              Divider(color: context.hc.line),
              Facts([
                (
                  'Amount',
                  '${rupees(t.paise)} · ${t.status == TxnStatus.unread ? 'unclear' : (t.inflow ? 'credit' : 'debit')}',
                ),
                if (t.acct.isNotEmpty) ('Account', t.acct),
                if (t.vpa.isNotEmpty) (t.inflow ? 'From' : 'Paid to', t.vpa),
                if (t.ref.isNotEmpty) ('UPI Ref', t.ref),
              ]),
              if (dup != null)
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Text(
                        '2nd SMS · ${dup.sender} · ${time12(dup.when)}',
                        style: T.s.copyWith(color: context.hc.muted),
                      ),
                    ),
                    switch (s.dup) {
                      null => const HBadge('Duplicate?', tone: Tone.dup),
                      DupChoice.merged => const HBadge('Merged'),
                      DupChoice.kept => const HBadge('Kept'),
                    },
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
