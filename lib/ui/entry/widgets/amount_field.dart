// The big amount, typed on the number keyboard.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/utils/format.dart';

/// The big amount, typed on the number keyboard (see [amountOk]); green for
/// money in.
class AmountField extends StatelessWidget {
  const AmountField({super.key, required this.onChanged, required this.income});
  final ValueChanged<String> onChanged;
  final bool income;

  @override
  Widget build(BuildContext context) {
    final hc = context.hc;
    final style = T.num.copyWith(fontSize: 52, height: 60 / 52, fontWeight: FontWeight.w400, letterSpacing: -1.6);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: 4,
      children: [
        Text(currency.symbol.trim(), style: TextStyle(fontSize: 28, color: hc.faint)),
        IntrinsicWidth(
          child: Semantics(
            label: 'Amount',
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 40, maxWidth: 260),
              child: TextField(
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.center,
                inputFormatters: [TextInputFormatter.withFunction((old, v) => amountOk(v.text) ? v : old)],
                onChanged: onChanged,
                cursorColor: hc.accent,
                style: style.copyWith(color: income ? hc.down : hc.ink),
                decoration: InputDecoration.collapsed(
                  hintText: '0',
                  hintStyle: style.copyWith(color: hc.faint),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
