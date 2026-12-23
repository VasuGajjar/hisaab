// The currency picker.
import 'package:flutter/material.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/sheet.dart';
import 'package:tracker/utils/format.dart';

/// Every currency in a sheet; the one picked is what amounts are shown in.
Future<void> pickCurrency(BuildContext context, void Function(Currency) onPick) => showHSheet<void>(
  context,
  (c) => SheetBody(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        const Text('Currency', style: T.h),
        Text("Changes how amounts are shown. They aren't converted.", style: T.s.copyWith(color: c.hc.muted)),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final (i, cur) in currencies.indexed)
                Opt(
                  cur.name,
                  count: cur.tag,
                  on: cur == currency,
                  radio: true,
                  last: i == currencies.length - 1,
                  onTap: () {
                    onPick(cur);
                    Navigator.pop(c);
                  },
                ),
            ],
          ),
        ),
      ],
    ),
  ),
);
