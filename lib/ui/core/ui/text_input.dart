// Text fields and their labels.

import 'package:flutter/material.dart';
import 'package:tracker/ui/core/themes/theme.dart';

/// A small capital label over a field or chip group.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.trailing});
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(text.toUpperCase(), style: T.cap.copyWith(color: context.hc.muted)),
      ),
      if (trailing != null) Text(trailing!, style: T.s.copyWith(color: context.hc.faint)),
    ],
  );
}

/// An outlined 48 dp text field, its label above it.
class InkField extends StatefulWidget {
  const InkField({super.key, this.label, this.hint, this.initial, this.onChanged});

  final String? label, hint, initial;
  final ValueChanged<String>? onChanged;

  @override
  State<InkField> createState() => _InkFieldState();
}

class _InkFieldState extends State<InkField> {
  late final _c = TextEditingController(text: widget.initial);
  final _f = FocusNode();

  @override
  void initState() {
    super.initState();
    _f.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (widget.label != null) FieldLabel(widget.label!),
        GestureDetector(
          onTap: _f.requestFocus,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: hc.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _f.hasFocus ? hc.ink : hc.line),
            ),
            alignment: Alignment.centerLeft,
            child: TextField(
              controller: _c,
              focusNode: _f,
              onChanged: widget.onChanged,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration.collapsed(
                hintText: widget.hint ?? widget.label,
                hintStyle: TextStyle(color: hc.faint),
              ),
              style: TextStyle(fontSize: 15, height: 20 / 15, color: hc.ink),
            ),
          ),
        ),
      ],
    );
  }
}
