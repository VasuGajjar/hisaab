// The flows behind rows that are mostly a dialog or a file: export, backup,
// import (also offered by onboarding), and adding a bank (also onboarding).
import 'package:flutter/material.dart';
import 'package:tracker/routing/routes.dart';
import 'package:tracker/ui/core/ui/dialog.dart';
import 'package:tracker/ui/core/ui/snack.dart';
import 'package:tracker/ui/settings/view_models/settings_cubit.dart';
import 'package:tracker/utils/format.dart';

/// Picks a range of days, then saves them as CSV where the user chooses.
Future<void> exportCsv(BuildContext context, SettingsCubit cubit) async {
  final now = cubit.now;
  final range = await showDateRangePicker(
    context: context,
    firstDate: DateTime(2020),
    lastDate: now,
    initialDateRange: DateTimeRange(start: monthStart(now), end: now),
    helpText: 'Export which days?',
    saveText: 'Export',
  );
  if (range == null || !context.mounted) return;
  final msg = await cubit.exportCsv(range.start, range.end);
  if (context.mounted) toast(context, msg);
}

/// Saves everything (payments, categories, rules, settings) as one file
/// where the user picks.
Future<void> backupData(BuildContext context, SettingsCubit cubit) async {
  final msg = await cubit.backup();
  if (context.mounted) toast(context, msg);
}

/// Replaces everything with a backup file the user picks (asking first when
/// [confirmFirst]: there's a ledger to lose), then opens Home.
Future<void> importBackup(
  BuildContext context, {
  required bool confirmFirst,
  required Future<({bool imported, String? error})> Function() run,
}) async {
  if (confirmFirst) {
    final sure = await confirm(
      context,
      title: 'Import a backup?',
      text: "Everything on this phone is replaced with what's in the backup. Back up first to keep it.",
      action: 'Choose file',
    );
    if (!sure || !context.mounted) return;
  }
  final r = await run();
  if (!context.mounted) return;
  if (r.error case final msg?) return toast(context, msg);
  if (!r.imported) return;
  toast(context, 'Backup imported');
  restart(context, Routes.dashboard());
}

/// Asks for a bank's name and what its SMS say, then has [add] read them.
Future<void> askAddBank(BuildContext context, void Function(String name, String words) add) async {
  final v = await askText(context, 'Add a bank', [
    ('Bank', 'e.g. Saraswat'),
    ('Known by', 'words or sender ID, e.g. Saraswat, SARBNK'),
  ]);
  if (v == null) return;
  if (v[0].isEmpty) {
    if (context.mounted) toast(context, 'Needs a bank name.');
    return;
  }
  add(v[0], v[1]);
  if (context.mounted) toast(context, 'SMS naming ${v[0]} will be read');
}
