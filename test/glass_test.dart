// Liquid Glass only on the floating layer, and never on glass: solid with
// Glass effects off and inside a sheet.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lg;
import 'package:tracker/theme.dart';
import 'package:tracker/widgets.dart';

void main() {
  Future<int> liquid(WidgetTester tester, Widget w, {bool glass = true}) async {
    await tester.pumpWidget(MaterialApp(theme: hisaabTheme(Brightness.light, glass: glass), home: Scaffold(body: w)));
    return find.byType(lg.GlassContainer).evaluate().length;
  }

  const button = GlassIconButton(icon: Icons.close, tooltip: 'Close');

  testWidgets('floating glass is Liquid Glass; content is not', (tester) async {
    expect(await liquid(tester, button), 1);
    expect(await liquid(tester, const Glass(child: Text('card'))), 0);
  });

  testWidgets('solid with Glass effects off', (tester) async {
    expect(await liquid(tester, button, glass: false), 0);
  });

  testWidgets('a sheet is glass; what sits on it is solid', (tester) async {
    expect(await liquid(tester, const GlassSheet(child: button)), 1);
  });
}
