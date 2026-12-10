// Banks & SMS formats: which banks' SMS are read, and the formats learned.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/controls.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/settings/view_models/banks_cubit.dart';
import 'package:tracker/ui/settings/widgets/data_actions.dart';

class BanksScreen extends StatelessWidget {
  const BanksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<BanksCubit>();
    return BlocBuilder<BanksCubit, BanksState>(
      builder: (context, s) => SubPage(
        'Banks & SMS formats',
        action: ('Add', () => askAddBank(context, cubit.addBank)),
        [
          const Note(
            'An SMS is read when its sender ID or text names one of these banks, like JD-AXISBK or “…your Axis Bank a/c”, '
            'and it reads as a payment. Everything else is dropped and never stored.',
          ),
          const SecLabel('Banks', top: 8),
          CardGroup([
            for (final b in s.banks)
              Li(
                title: b.bank.name,
                sub: b.bank.dupOnly
                    ? 'Only used to spot duplicates'
                    : b.accounts.isNotEmpty
                    ? b.accounts.map((l) => '••$l').join(' · ')
                    : b.added
                    ? 'Known by ${b.bank.words.join(', ')}'
                    : 'No SMS seen yet',
                subMono: b.accounts.isNotEmpty,
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                onTap: () => cubit.setBankOn(b.bank.name, !b.on),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (b.added)
                      RowAction('Remove', () => cubit.removeBank(b.bank.name), semanticLabel: 'Remove ${b.bank.name}'),
                    HSwitch(value: b.on, onChanged: (v) => cubit.setBankOn(b.bank.name, v)),
                  ],
                ),
              ),
          ]),
          const SecLabel('Learned formats'),
          if (s.formats.isEmpty)
            const Note(
              "None yet. When you fill in an SMS Hisaab couldn't read, it can learn that format and read the next ones by itself.",
            )
          else
            CardGroup([
              for (final f in s.formats)
                Li(
                  title: '${f.inflow ? 'Money in from' : 'Paid to'} ${f.name}',
                  sub: f.shape,
                  subMono: true,
                  padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                  trailing: RowAction(
                    'Forget',
                    () => cubit.forgetFormat(f.shape),
                    semanticLabel: 'Forget format for ${f.name}',
                  ),
                ),
            ]),
        ],
      ),
    );
  }
}
