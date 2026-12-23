// The snackbar: an ink pill.

import 'package:flutter/material.dart';
import 'package:tracker/ui/core/themes/theme.dart';

/// A snackbar: an ink pill.
void toast(BuildContext context, String msg) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      content: SnackPill(msg),
      duration: const Duration(seconds: 6),
      persist: false,
    ),
  );

/// The snackbar's pill; also the queue's "Filed · Undo" on the page.
class SnackPill extends StatelessWidget {
  const SnackPill(this.msg, {super.key, this.onUndo});
  final String msg;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: EdgeInsets.fromLTRB(18, 4, onUndo == null ? 18 : 6, 4),
      decoration: BoxDecoration(color: hc.ink, borderRadius: BorderRadius.circular(24)),
      child: Row(
        children: [
          Expanded(
            child: Text(
              msg,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: T.b.copyWith(color: hc.bg),
            ),
          ),
          if (onUndo != null)
            TextButton(
              onPressed: onUndo,
              style: TextButton.styleFrom(foregroundColor: hc.bg, minimumSize: const Size(0, 40)),
              child: const Text('Undo'),
            ),
        ],
      ),
    );
  }
}
