// A single item's page: it pops with a message, shown as a snackbar.
import 'package:flutter/material.dart';
import 'package:tracker/ui/entry/widgets/entry_form.dart';

class EntryScreen extends StatelessWidget {
  const EntryScreen({super.key});

  @override
  Widget build(BuildContext context) => EntryForm(onDone: (r) => Navigator.pop(context, r.msg));
}
