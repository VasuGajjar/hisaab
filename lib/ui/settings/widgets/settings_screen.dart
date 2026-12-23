// Settings: the list of what to organise, how to capture, and what to do with the data.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/routing/routes.dart';
import 'package:tracker/ui/core/ui/button.dart';
import 'package:tracker/ui/core/ui/list.dart';
import 'package:tracker/ui/core/ui/page.dart';
import 'package:tracker/ui/core/ui/scrollable_column.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/ui/settings/view_models/settings_cubit.dart';
import 'package:tracker/ui/settings/widgets/currency_sheet.dart';
import 'package:tracker/ui/settings/widgets/data_actions.dart';
import 'package:tracker/ui/shared/widgets/data_flows.dart';
import 'package:tracker/utils/format.dart';

/// Pushed from Home's bar.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SettingsCubit>();
    return BlocBuilder<SettingsCubit, SettingsState>(
      builder: (context, s) {
        Li link(String title, String? value, VoidCallback onTap) => Li(
          title: title,
          value: value,
          trailing: chevron,
          onTap: onTap,
          padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
        );

        return LitePage(
          bar: const NavBar(title: 'Settings', leading: BackBtn()),
          body: ScrollableColumn(
            children: [
              const SecLabel('Organise', top: 8),
              CardGroup([
                link('Categories', '${s.categories}', () => go(context, Routes.categories())),
                link('Tags', '${s.tags}', () => go(context, Routes.tags())),
                link('Remembered payees', '${s.rules}', () => go(context, Routes.rules())),
                link('Accounts', s.accounts, () => go(context, Routes.accounts())),
                link('Currency', s.currency, () => pickCurrency(context, cubit.setCurrency)),
              ]),
              const SecLabel('Capture'),
              CardGroup([
                SwitchRow(
                  title: 'Daily reminder',
                  sub: '${hm12(s.reminderAt.hour, s.reminderAt.minute)} · tap to change',
                  value: s.reminderOn,
                  onChanged: (v) async {
                    final why = await cubit.setReminder(v);
                    if (why != null && context.mounted) toast(context, why);
                  },
                  onTap: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: s.reminderAt,
                      initialEntryMode: TimePickerEntryMode.input,
                    );
                    if (t != null) cubit.setReminderAt(t);
                  },
                ),
                SwitchRow(
                  title: 'Auto-file known payees',
                  sub: '0 taps, with Undo',
                  value: s.autoFile,
                  onChanged: cubit.setAutoFile,
                ),
                SwitchRow(
                  title: 'Keep raw SMS',
                  sub: '30 days, then deleted',
                  value: s.keepRaw,
                  onChanged: cubit.setKeepRaw,
                ),
                link('Banks & SMS formats', '${s.banksOn} banks', () => go(context, Routes.banks())),
              ]),
              const SecLabel('Data'),
              CardGroup([
                link('Export CSV', null, () => exportCsv(context, cubit)),
                link('Back up to a file', 'everything', () => backupData(context, cubit)),
                link(
                  'Import a backup',
                  null,
                  () => importBackup(context, confirmFirst: cubit.hasLedger, run: cubit.importBackup),
                ),
              ]),
              const SecLabel('About'),
              CardGroup([link('About & privacy', 'repo, support', () => go(context, Routes.about()))]),
              const Note(
                'Everything stays on this phone. No account needed.',
                padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
                faint: true,
              ),
            ],
          ),
        );
      },
    );
  }
}
