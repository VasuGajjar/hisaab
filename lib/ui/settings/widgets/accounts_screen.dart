// Accounts: yours, and the payees that are you. Money moving between them is
// a transfer: never spend, never income.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/data/models/account.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/dialog.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/core/ui/sheet.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/ui/settings/view_models/accounts_cubit.dart';
import 'package:tracker/utils/format.dart';

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final hc = context.hc, cubit = context.read<AccountsCubit>();
    final add = TextStyle(fontWeight: FontWeight.w600, color: hc.accent);
    return BlocBuilder<AccountsCubit, AccountsState>(
      builder: (context, s) => SubPage('Accounts', [
        const Note('Money moving between your own accounts is a transfer: never spend, never income.'),
        const SecLabel('Bank accounts', top: 8),
        CardGroup([
          for (final a in s.accounts)
            Li(
              title: a.alias.isEmpty ? '${a.bank} ••${a.last4}' : a.alias,
              sub: a.alias.isEmpty ? null : '${a.bank} ••${a.last4}',
              subMono: true,
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              onTap: () => _rename(context, cubit, a),
              trailing: RowAction(
                a.alias.isEmpty ? 'Name it' : 'Rename',
                () => _rename(context, cubit, a),
                danger: false,
              ),
            ),
          Li(
            title: 'Add an account',
            sub: 'One with no SMS here: another bank, a wallet',
            titleStyle: add,
            onTap: () => _addAccount(context, cubit),
          ),
        ]),
        const SecLabel('Your UPI IDs'),
        CardGroup([
          for (final p in s.mine)
            Li(
              title: p.name,
              sub: p.key.startsWith('name:') ? 'By name in the SMS' : p.key,
              subMono: !p.key.startsWith('name:'),
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              trailing: RowAction('Not me', () => cubit.setOwnPayee(p.id, false)),
            ),
          Li(
            title: 'Mark a payee as you',
            sub: 'e.g. your own UPI ID in another app',
            titleStyle: add,
            onTap: () => _pickPayee(context, cubit),
          ),
        ]),
      ]),
    );
  }

  Future<void> _addAccount(BuildContext context, AccountsCubit cubit) async {
    // Digits last: askText gives the last field the number keyboard.
    final v = await askText(context, 'Add an account', [
      ('Bank or wallet', 'e.g. SBI'),
      ('Name (optional)', 'e.g. Salary, Joint'),
      ('Last digits', 'e.g. 1234'),
    ], keyboard: TextInputType.number);
    if (v == null) return;
    if (v[0].isEmpty || !RegExp(r'^\d{3,4}$').hasMatch(v[2])) {
      if (context.mounted) toast(context, 'Needs a bank and the last 3 or 4 digits.');
      return;
    }
    cubit.addAccount(v[0], v[2], v[1]);
  }

  /// A name to tell two accounts at one bank apart; blank clears it.
  Future<void> _rename(BuildContext context, AccountsCubit cubit, Account a) async {
    final v = await askText(
      context,
      '${a.bank} ••${a.last4}',
      [('Name', 'e.g. Salary, Joint')],
      action: 'Save',
      initial: [a.alias],
    );
    if (v != null) cubit.setAlias(a.id, v.first);
  }

  Future<void> _pickPayee(BuildContext context, AccountsCubit cubit) async {
    final list = cubit.state.others;
    final id = await showHSheet<int>(
      context,
      (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .6,
        maxChildSize: .95,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Which payee is you?', style: T.h),
            ),
            if (list.isEmpty) const Note('No payees yet.'),
            for (final p in list)
              Li(
                title: p.name,
                sub: '${p.key.startsWith('name:') ? 'By name' : p.key} · ${plural(p.count, 'payment')}',
                padding: const EdgeInsets.symmetric(vertical: 4),
                onTap: () => Navigator.pop(c, p.id),
              ),
          ],
        ),
      ),
    );
    if (id == null) return;
    cubit.setOwnPayee(id, true);
    if (context.mounted) toast(context, 'Payments with them now count as transfers');
  }
}
