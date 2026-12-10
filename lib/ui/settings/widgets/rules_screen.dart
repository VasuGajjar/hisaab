// Remembered payees: the payees whose payments file themselves.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/money.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/settings/view_models/rules_cubit.dart';
import 'package:tracker/ui/settings/widgets/category_sheets.dart';
import 'package:tracker/utils/format.dart';

class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<RulesCubit>();
    return BlocBuilder<RulesCubit, RulesState>(
      builder: (context, s) => SubPage('Remembered payees', [
        Note(
          s.autoFile
              ? 'Payments to these payees are filed with no tap (Auto-file is on).'
              : 'Payments to these payees offer their category as the 1-tap choice.',
        ),
        if (s.rules.isEmpty)
          const EmptyState(
            title: 'No rules yet',
            text: 'Leave “Remember” on when you file a payment and its payee shows up here.',
          )
        else
          CardGroup([
            for (final r in s.rules)
              Li(
                leading: Dot(r.cat.of(context)),
                title: r.name,
                sub: '→ ${r.cat.full} · ${plural(r.count, 'payment')}',
                padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                onTap: () async {
                  final c = await pickCategory(context, selected: r.cat);
                  if (c != null) cubit.setRule(r.id, c);
                },
                trailing: RowAction('Forget', () => cubit.setRule(r.id, null), semanticLabel: 'Forget rule'),
              ),
          ]),
      ]),
    );
  }
}
