// The flows behind Settings' file rows: export and backup.
import 'package:flutter/material.dart';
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
