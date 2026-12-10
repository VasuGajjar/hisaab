// Navigation: pages pushed from anywhere in the app.
import 'package:flutter/material.dart';
import 'package:tracker/ui/core/ui/snack.dart';

/// Pushes a full-screen page that pops with a message, shown as a snackbar.
Future<void> openPage(BuildContext context, Widget page) async {
  final msg = await Navigator.of(context).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => page));
  if (msg != null && context.mounted) toast(context, msg);
}
