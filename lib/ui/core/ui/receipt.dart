// What the SMS said: a dashed card, mono text, the facts marked.

import 'package:flutter/material.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/dashed.dart';

class Receipt extends StatelessWidget {
  const Receipt({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return Dashed(
      color: context.isDark ? hc.faint.withValues(alpha: .5) : const Color(0xFFD6D6DC),
      radius: 18,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: hc.card, borderRadius: BorderRadius.circular(18)),
        child: DefaultTextStyle.merge(
          style: T.monoS.copyWith(height: 19 / 12, color: hc.muted),
          child: IconTheme.merge(
            data: IconThemeData(color: hc.muted, size: 18),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The SMS card's top line: sender · when, and something on the right.
class ReceiptHead extends StatelessWidget {
  const ReceiptHead(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 24),
    child: Row(
      spacing: 6,
      children: [
        const Icon(Icons.sms_outlined, size: 18),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.s.copyWith(color: context.hc.muted),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Raw SMS text; [brackets] become marked facts.
class RawSms extends StatelessWidget {
  const RawSms(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final spans = <TextSpan>[];
    text.splitMapJoin(
      RegExp(r'\[([^\]]*)\]'),
      onMatch: (m) {
        spans.add(
          TextSpan(
            text: m[1],
            style: TextStyle(backgroundColor: hc.mark, color: hc.ink),
          ),
        );
        return '';
      },
      onNonMatch: (s) {
        spans.add(TextSpan(text: s));
        return '';
      },
    );
    return Text.rich(
      TextSpan(children: spans),
      style: T.monoS.copyWith(height: 19 / 12, color: hc.muted),
    );
  }
}

/// Label | value pairs read from an SMS.
class Facts extends StatelessWidget {
  const Facts(this.rows, {super.key});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    return Column(
      spacing: 4,
      children: [
        for (final (k, v) in rows)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              SizedBox(
                width: 64,
                child: Text(
                  k,
                  style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: hc.muted),
                ),
              ),
              Expanded(
                child: Text(
                  v,
                  style: T.monoS.copyWith(fontSize: 12.5, height: 18 / 12.5, color: hc.ink),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
