// Dialogs.

import 'package:flutter/material.dart';
import 'package:tracker/ui/core/themes/theme.dart';

/// A dialog with one text field per (label, hint); null when cancelled.
Future<List<String>?> askText(
  BuildContext context,
  String title,
  List<(String label, String hint)> fields, {
  String action = 'Add',
  TextInputType? keyboard,
  List<String> initial = const [],
}) async {
  final cs = [for (final (i, _) in fields.indexed) TextEditingController(text: initial.elementAtOrNull(i))];
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title, style: T.h),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          for (final (i, (label, hint)) in fields.indexed)
            TextField(
              controller: cs[i],
              autofocus: i == 0,
              keyboardType: i == fields.length - 1 ? keyboard : null,
              decoration: InputDecoration(labelText: label, hintText: hint),
              onSubmitted: i == fields.length - 1 ? (_) => Navigator.pop(d, true) : null,
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(d, true), child: Text(action)),
      ],
    ),
  );
  return ok == true ? [for (final c in cs) c.text.trim()] : null;
}

/// A yes/no dialog: Cancel, and [action] (in red when [danger]). true: confirmed.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title, style: T.h),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            style: danger ? TextButton.styleFrom(foregroundColor: d.hc.up) : null,
            child: Text(action),
          ),
        ],
      ),
    ) ==
    true;
