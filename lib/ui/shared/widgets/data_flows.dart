// Flows that Settings and Onboarding both offer: importing a backup, and
// adding a bank. The caller hands in what its cubit does.
import 'package:flutter/material.dart';
import 'package:tracker/routing/routes.dart';
import 'package:tracker/ui/core/ui/dialog.dart';
import 'package:tracker/ui/core/ui/snack.dart';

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
