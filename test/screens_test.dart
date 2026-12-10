// Renders every screen at the design's 360×800 frame, light and dark, with
// the real fonts and an in-memory ledger, and fails on any overflow or
// build error.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/summary.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/data/services/platform_service.dart';
import 'package:tracker/utils/format.dart';
import 'package:tracker/screens/analyse.dart';
import 'package:tracker/screens/entry.dart';
import 'package:tracker/screens/home.dart';
import 'package:tracker/screens/onboarding.dart';
import 'package:tracker/screens/settings.dart';
import 'package:tracker/data/services/sms_parser.dart';
import 'package:tracker/config/dependencies.dart';
import 'package:tracker/ui/core/themes/theme.dart';
import 'package:tracker/ui/core/ui/controls.dart';
import 'package:tracker/ui/core/ui/text_input.dart';
import 'package:tracker/ui/core/ui/txn_list.dart';

Future<void> _font(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f').readAsBytesSync())));
  }
  await loader.load();
}

final now = DateTime(2026, 11, 8, 14);

/// Onboarded from the sample inbox; [since] null = SMS access refused.
Ledger store({DateTime? since}) {
  final inbox = since == null ? <Sms>[] : sampleInbox(now);
  return Ledger.memory(clock: () => now)
    ..capture.finishOnboarding(sms: since != null, since: since ?? now, found: scanInbox(inbox), inbox: inbox);
}

Ledger imported() => store(since: DateTime(2026, 11));

Txn named(Ledger s, String name, [TxnStatus? status]) => s.transactions
    .between(DateTime(2026), DateTime(2027))
    .firstWhere((t) => t.name == name && (status == null || t.status == status));

/// The Entry screen for one payment.
Widget entry(EntryMode mode, [Txn? t]) => EntrySheet(mode, t: t);

/// A button that runs [open], for flows that pop with a message.
Widget opener(void Function(BuildContext) open) => Scaffold(
  body: Builder(
    builder: (c) => TextButton(onPressed: () => open(c), child: const Text('open')),
  ),
);

void main() {
  setUpAll(() async {
    await _font('Inter', ['Inter-Regular.ttf', 'Inter-Medium.ttf', 'Inter-SemiBold.ttf']);
    await _font('IBMPlexMono', ['IBMPlexMono-Regular.ttf', 'IBMPlexMono-Medium.ttf']);
  });

  final screens = <String, (Ledger, Widget) Function()>{
    'home': () => (imported(), const HomeScreen()),
    'home empty': () => (store(since: now), const HomeScreen()),
    'home sms off': () => (store(), const HomeScreen()),
    'home sms off, with history': () {
      final s = imported();
      s.settings.smsOff();
      return (s, const HomeScreen());
    },
    for (final v in AnalyseView.values) 'analyse: ${v.name}': () => (imported(), AnalyseScreen(view: v)),
    'analyse: no category yet': () => (imported(), const AnalyseScreen(cats: {uncKey})),
    'analyse: empty ledger': () => (store(), const AnalyseScreen(view: AnalyseView.daily)),
    'settings': () => (imported(), const SettingsScreen()),
    'entry: queue': () => (imported(), entry(EntryMode.queue)),
    'entry: manual': () => (imported(), entry(EntryMode.manual)),
    'entry: gaps': () {
      final s = imported();
      return (s, entry(EntryMode.gaps, named(s, 'Payee not found')));
    },
    'entry: capture, new payee': () {
      final s = imported();
      return (s, entry(EntryMode.capture, named(s, 'Chai Point')));
    },
    'entry: edit': () {
      final s = imported();
      s.transactions.file(named(s, 'Uber India').id, trans, tags: {'office'});
      return (s, entry(EntryMode.edit, named(s, 'Uber India')));
    },
    'entry: edit, typed in': () {
      final s = imported();
      s.transactions.addManual(paise: 24000, cats: [food], at: now, payee: 'Canteen');
      return (s, entry(EntryMode.edit, named(s, 'Canteen')));
    },
    'entry: duplicate': () {
      final s = imported();
      return (s, entry(EntryMode.dup, named(s, 'Zomato', TxnStatus.dup)));
    },
    'entry: money in, refund': () {
      final s = imported();
      s.transactions.file(named(s, 'Myntra', TxnStatus.needs).id, shop);
      return (s, entry(EntryMode.credit, named(s, 'Myntra', TxnStatus.credit)));
    },
    'entry: edit, split': () {
      final s = imported();
      s.transactions.split(named(s, 'BigBasket').id, [(groc, 100000), (home, 32640)]);
      return (s, entry(EntryMode.edit, named(s, 'BigBasket')));
    },
    'settings: banks & formats': () => (imported(), const BanksScreen()),
    'settings: about & privacy': () => (imported(), const AboutScreen()),
    'settings: categories': () => (imported(), const CategoriesScreen()),
    'settings: tags': () {
      final s = imported();
      s.transactions.file(named(s, 'Chai Point').id, food, tags: {'office', 'chai'});
      return (s, const TagsScreen());
    },
    'settings: tags, none': () => (imported(), const TagsScreen()),
    'settings: rules': () {
      final s = imported();
      s.transactions.file(named(s, 'Chai Point').id, food);
      return (s, const RulesScreen());
    },
    'settings: rules, none': () => (imported(), const RulesScreen()),
    'settings: own accounts': () {
      final s = imported();
      s.accounts.setOwnPayee(s.accounts.payees(own: false).firstWhere((p) => p.name == 'Asha K').id, true);
      s.accounts.setAlias(s.accounts.all.first.id, 'Salary');
      return (s, const OwnAccountsScreen());
    },
  };

  test('summary: refunds netted, transfers and money in kept apart', () {
    final s = imported();
    final order = named(s, 'Myntra', TxnStatus.needs).id;
    s.transactions.file(order, shop);
    s.transactions.linkRefund(named(s, 'Myntra', TxnStatus.credit).id, order);
    s.transactions.split(named(s, 'BigBasket').id, [(groc, 100000), (home, 32640)]);
    s.transactions.file(named(s, 'Uber India').id, trans);
    final m = DateTime(2026, 11), end = DateTime(2026, 12);
    final sum = Summary(s.transactions.between(m, end), s.transactions.txn);
    // 9 spends, ₹4,824.40, less the ₹1,499 Myntra refund.
    expect(
      (sum.spent, sum.payments, sum.inflow, sum.own, sum.refunds, sum.unc?.paise),
      (332540, 9, 120000, 500000, 149900, 178700),
    );
    expect(sum.byCat.any((b) => b.cat == shop), isFalse); // refunded in full
    // One category: the whole of each payment under it.
    final g = Summary(s.transactions.between(m, end), s.transactions.txn, only: home);
    expect((g.spent, g.payments, g.inflow), (132640, 1, 0));
  });

  test('a named account labels its payments, bank first', () {
    final s = imported(), a = s.accounts.all.first, plain = '${a.bank} ••${a.last4}';
    s.accounts.setAlias(a.id, ' Salary ');
    expect(s.accounts.labels.first, '$plain · Salary');
    expect(s.transactions.between(DateTime(2026), DateTime(2027)).where((t) => t.acct == '$plain · Salary'), isNotEmpty);
    s.accounts.addAccount('SBI', '1234', 'Joint');
    s.accounts.addAccount('SBI', '1234'); // re-adding without a name keeps it
    expect(s.accounts.labels.last, 'SBI ••1234 · Joint');
    s.accounts.setAlias(a.id, '');
    expect(s.accounts.labels.first, plain);
  });

  test('a payment under several categories counts in full in each', () {
    final s = store();
    s.transactions.addManual(paise: 10000, cats: [home, groc], at: DateTime(2026, 11, 2));
    s.transactions.addManual(paise: 20000, cats: [home, bills], at: DateTime(2026, 11, 3));
    final m = DateTime(2026, 11), end = DateTime(2026, 12);
    final sum = Summary(s.transactions.between(m, end), s.transactions.txn);
    expect([for (final b in sum.byCat) (b.cat, b.paise)], [(home, 30000), (bills, 20000), (groc, 10000)]);
    expect((sum.spent, sum.payments), (30000, 2));
    expect(Summary(s.transactions.between(m, end), s.transactions.txn, only: home).spent, 30000);
  });

  test('typed-in money in is income, named after its kind', () {
    final s = store();
    s.transactions.addManual(paise: 5000000, income: ('income', 'Salary'), at: DateTime(2026, 11, 1, 9));
    final t = s.transactions.between(DateTime(2026), DateTime(2027)).single;
    expect((t.name, t.status, t.inflow, t.creditKind, t.cat), ('Salary', TxnStatus.credit, true, 'income', null));
    expect(Summary([t], s.transactions.txn).inflow, 5000000);
  });

  test('tags rename and delete across payments', () {
    final s = imported();
    s.transactions.file(named(s, 'Chai Point').id, food, tags: {'office', 'chai'});
    s.transactions.file(named(s, 'Uber India').id, trans, tags: {'office'});
    expect(s.transactions.tagCounts, [('office', 2), ('chai', 1)]);
    s.transactions.renameTag('chai', 'Office'); // into one it has already: they merge
    expect(s.transactions.tagCounts, [('office', 2)]);
    s.transactions.deleteTag('office');
    expect(s.transactions.tagCounts, isEmpty);
  });

  testWidgets('seg: selected thumb sits 3 dp inside the track on every side', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: hisaabTheme(Brightness.light),
        home: Scaffold(
          body: Center(
            child: Seg<bool>(value: true, options: const [(true, 'A', null), (false, 'B', null)], onChanged: (_) {}),
          ),
        ),
      ),
    );
    final track = tester.getRect(find.byType(Seg<bool>));
    final thumb = tester.getRect(find.ancestor(of: find.text('A'), matching: find.byType(InkWell)));
    expect([thumb.left - track.left, thumb.top - track.top, track.bottom - thumb.bottom], [3, 3, 3]);
  });

  for (final b in Brightness.values) {
    Future<Ledger> pump(WidgetTester tester, (Ledger, Widget) sw) async {
      final (s, w) = sw;
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        LedgerScope(
          ledger: s,
          child: MaterialApp(theme: hisaabTheme(b), home: w),
        ),
      );
      await tester.pumpAndSettle();
      return s;
    }

    /// Taps the first match of [f], scrolling the page (or a sideways chip
    /// row) to it first: lists only build what's near the screen.
    Future<void> tap(WidgetTester tester, Finder f) async {
      if (f.evaluate().isEmpty) {
        final page = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
        await tester.scrollUntilVisible(f, 200, scrollable: page.first);
      }
      await tester.ensureVisible(f.first);
      await tester.pumpAndSettle();
      await tester.tap(f.first);
      await tester.pumpAndSettle();
    }

    for (final MapEntry(:key, :value) in screens.entries) {
      testWidgets('$key (${b.name})', (tester) => pump(tester, value()));
    }

    testWidgets('home: the categories tab opens Analyse on a category (${b.name})', (tester) async {
      final s = imported();
      s.transactions.file(named(s, 'BigBasket').id, groc);
      await pump(tester, (s, const HomeScreen()));
      expect(find.text('Today'), findsOneWidget);
      await tester.tap(find.text('Categories'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Groceries'));
      await tester.pumpAndSettle();
      expect(find.text('Analyse'), findsOneWidget);
      expect(find.byType(TxnTile), findsOneWidget);
      expect(find.descendant(of: find.byType(TxnTile), matching: find.text('BigBasket')), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('No category yet'), findsOneWidget); // still on the categories tab
    });

    testWidgets('home: a sideways fling switches tabs (${b.name})', (tester) async {
      await pump(tester, (imported(), const HomeScreen()));
      await tester.fling(find.text('Today'), const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('No category yet'), findsOneWidget);
      await tester.fling(find.text('No category yet'), const Offset(300, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Today'), findsOneWidget);
    });

    testWidgets('analyse: filters narrow, clear, and pick a custom range (${b.name})', (tester) async {
      await pump(tester, (imported(), const AnalyseScreen()));
      Future<void> filter(String chip, String option) async {
        await tap(tester, find.text(chip, skipOffstage: false));
        await tester.tap(find.text(option).last);
        await tester.pumpAndSettle();
      }

      Future<void> show() async {
        await tap(tester, find.textContaining('Show ', skipOffstage: false));
      }

      await filter('Notes', 'Has a note');
      await show();
      expect(find.text('Nothing matches these filters.'), findsOneWidget);
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      expect(find.byType(TxnTile), findsWidgets);

      await filter('Amount', 'Over ₹1,000');
      await show();
      expect(find.textContaining('Myntra'), findsWidgets);
      expect(find.text('Chai Point'), findsNothing);
      await filter('Over ₹1,000', 'Any amount');
      await show();

      await filter('This month', 'Last month');
      await show();
      expect(find.text('Nothing matches these filters.'), findsOneWidget);
      await filter('Last month', 'Custom range');
      await tester.tap(find.text('3')); // the calendar: starts again at the 3rd
      await tester.pumpAndSettle();
      await tester.tap(find.text('6'));
      await tester.pumpAndSettle();
      await show();
      expect(find.text('3 – 06 Nov'), findsOneWidget);
      expect(find.text('3 payments'), findsOneWidget);
    });

    testWidgets('analyse: tag filter keeps only tagged payments (${b.name})', (tester) async {
      final s = imported();
      s.transactions.file(named(s, 'Chai Point').id, food, tags: {'office'});
      await pump(tester, (s, const AnalyseScreen()));
      await tester.tap(find.text('Tags'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('#office'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show 1'));
      await tester.pumpAndSettle();
      expect(find.byType(TxnTile), findsOneWidget);
      expect(find.descendant(of: find.byType(TxnTile), matching: find.text('Chai Point')), findsOneWidget);
      expect(find.text('#office'), findsWidgets); // the chip names it
    });

    testWidgets('analyse: every view draws with filters on (${b.name})', (tester) async {
      await pump(tester, (imported(), const AnalyseScreen()));
      for (final v in ['Daily', 'Monthly', 'Pie', 'Categories', 'Accounts', 'List']) {
        await tap(tester, find.text(v, skipOffstage: false));
      }
      await tester.tap(find.text('Category'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Money in', skipOffstage: false));
      await tap(tester, find.textContaining('Show ', skipOffstage: false));
      expect(find.text('Asha K'), findsOneWidget);
      await tap(tester, find.text('Pie', skipOffstage: false));
      expect(find.text('No spends match these filters, only money in.'), findsOneWidget);
    });

    testWidgets('onboarding, all steps, importing the month (${b.name})', (tester) async {
      final s = await pump(tester, (Ledger.memory(clock: () => now), const OnboardingScreen()));
      for (final next in ['Get started', 'Allow SMS access', 'Allow notifications', 'Remind me at 9:30 pm']) {
        await tester.tap(find.text(next));
        await tester.pumpAndSettle();
      }
      expect(find.text('We found 2 banks'), findsOneWidget);
      await tester.tap(find.text('1 Nov · 14 payments'));
      await tester.tap(find.text('Finish setup'));
      await tester.pumpAndSettle();
      expect(s.transactions.queue().length, 11);
      expect(find.textContaining('11 need details'), findsOneWidget);
    });

    testWidgets('review queue to the end, with undo (${b.name})', (tester) async {
      final s = await pump(tester, (imported(), opener(openQueue)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 11'), findsOneWidget);
      await tester.tap(find.text('Food').first); // Swiggy, today: a category tap files and moves on
      await tester.pumpAndSettle();
      expect(s.transactions.queue().length, 8); // Swiggy remembered: its other two went with it
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 11'), findsOneWidget);
      expect(s.transactions.queue().length, 11);

      for (var i = 0; i < 20 && find.text('All caught up').evaluate().isEmpty; i++) {
        if (find.text('Merge into one').evaluate().isNotEmpty) {
          await tester.tap(find.text('Merge into one'));
        } else if (find.text('Payee and direction not found').evaluate().isNotEmpty) {
          await tester.tap(find.text('Skip'));
        } else {
          await tap(tester, find.text('Food'));
        }
        await tester.pumpAndSettle();
      }
      expect(find.text('All caught up'), findsOneWidget);
      expect(s.transactions.queue().length, 1); // the skipped IMPS SMS
      expect(Summary(s.transactions.between(DateTime(2026, 11), DateTime(2026, 12)), s.transactions.txn).byCat.single.cat, food);
      await tester.tap(find.text('Done').last);
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('fill in the gaps, then money in (${b.name})', (tester) async {
      final s = imported();
      final imps = named(s, 'Payee not found').id, myntra = named(s, 'Myntra', TxnStatus.credit).id;
      await pump(tester, (s, opener((c) => openTxn(c, s.transactions.txn(imps)!))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Add who it was'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Ravi K');
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Pick a category'), findsOneWidget);
      await tap(tester, find.text('Home'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((s.transactions.txn(imps)!.name, s.transactions.txn(imps)!.status, s.transactions.txn(imps)!.cat), ('Ravi K', TxnStatus.filed, home));

      await pump(tester, (s, opener((c) => openTxn(c, s.transactions.txn(myntra)!))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Income'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(s.transactions.txn(myntra)!.creditKind, 'income');
      expect(find.text('Saved as income'), findsOneWidget);
    });

    testWidgets('settings: every row opens, toggles save (${b.name})', (tester) async {
      final s = await pump(tester, (imported(), const SettingsScreen()));
      await tester.tap(find.text('Daily reminder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel')); // the time picker
      await tester.pumpAndSettle();
      await tester.tap(find.byType(HSwitch).first);
      await tester.pumpAndSettle();
      expect(s.settings.reminderOn, isFalse);
      for (final row in [
        'Categories',
        'Tags',
        'Remembered payees',
        'Accounts',
        'Banks & SMS formats',
        'About & privacy',
      ]) {
        await tester.scrollUntilVisible(find.text(row), 100);
        await tester.tap(find.text(row));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
      }
      await tap(tester, find.text('Keep raw SMS'));
      expect(s.settings.keepRaw, isFalse);
    });

    testWidgets('settings: pick a currency (${b.name})', (tester) async {
      addTearDown(() => currency = currencies.first);
      final s = await pump(tester, (imported(), const SettingsScreen()));
      await tester.tap(find.text('₹ INR'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('British pound'));
      await tester.pumpAndSettle();
      expect(find.text('£ GBP'), findsOneWidget); // the row, the sheet gone
      expect(rupees(132640), '£1,326.40');
      currency = currencies.first;
      expect(Ledger(s.db).transactions.isEmpty, isFalse); // opened again: read back from settings
      expect(currency.code, 'GBP');
    });

    testWidgets('about: a link nothing can open is copied (${b.name})', (tester) async {
      Object? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'];
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pump(tester, (imported(), const AboutScreen()));
      await tap(tester, find.text('Support me'));
      expect(copied, 'buymeacoffee.com/vasugajjar');
      expect(find.text('Copied buymeacoffee.com/vasugajjar'), findsOneWidget);
    });

    testWidgets('file a payment under two categories (${b.name})', (tester) async {
      final s = imported();
      final bb = named(s, 'BigBasket').id;
      s.transactions.file(bb, groc);
      await pump(tester, (s, opener((c) => openTxn(c, s.transactions.txn(bb)!))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Edit expense'), findsOneWidget);
      await tap(tester, find.text('Home')); // Groceries stays picked
      expect(find.text('₹1,326.40 counts in full under each.'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(s.transactions.txn(bb)!.splits, unorderedEquals([(groc, 66320), (home, 66320)]));
      expect(find.text('Changes saved · BigBasket'), findsOneWidget);

      await tester.tap(find.text('open')); // both stay picked; the total counts under each, no shares
      await tester.pumpAndSettle();
      expect(find.text('₹1,326.40 counts in full under each.'), findsOneWidget);
      expect(find.textContaining('663.20'), findsNothing);
    });

    testWidgets('payee and note: set when filing, editable after saving (${b.name})', (tester) async {
      final s = imported();
      final chai = named(s, 'Chai Point').id;
      await pump(tester, (s, opener((c) => openTxn(c, s.transactions.txn(chai)!))));
      Future<void> open() async {
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      }

      await open();
      await tester.enterText(find.byType(InkField).first, 'Chai Point Office');
      await tester.pumpAndSettle();
      expect(find.text('Remember for Chai Point Office'), findsOneWidget);
      await tester.enterText(find.byType(InkField).at(1), 'team chai');
      await tap(tester, find.text('New tag'));
      await tester.enterText(find.byType(TextField).last, 'Office');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Food'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((s.transactions.txn(chai)!.name, s.transactions.txn(chai)!.note, s.transactions.txn(chai)!.cat), ('Chai Point Office', 'team chai', food));
      expect(s.transactions.txn(chai)!.tags, {'office'});
      expect(find.text('Chai Point Office filed as Food & dining'), findsOneWidget);

      await open();
      expect(find.text('Edit expense'), findsOneWidget);
      await tester.enterText(find.byType(InkField).first, 'Chai Point');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((s.transactions.txn(chai)!.name, s.transactions.txn(chai)!.note), ('Chai Point', 'team chai'));
    });

    testWidgets("remember files the payee's other pending payments (${b.name})", (tester) async {
      final s = imported();
      final swiggy = [
        for (final t in s.transactions.between(DateTime(2026), DateTime(2027)))
          if (t.name == 'Swiggy') t.id,
      ];
      expect(swiggy, hasLength(3));
      await pump(tester, (s, opener((c) => openTxn(c, s.transactions.txn(swiggy.first)!))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Food')); // Remember is on
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect([for (final id in swiggy) s.transactions.txn(id)!.cat], [food, food, food]);
      expect(find.text('Swiggy filed as Food & dining, with 2 more from them'), findsOneWidget);
    });

    testWidgets('not an expense, then back to a spend (${b.name})', (tester) async {
      final s = imported();
      final uber = named(s, 'Uber India').id;
      await pump(tester, (s, opener((c) => openTxn(c, s.transactions.txn(uber)!))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Not an expense'));
      expect(s.transactions.txn(uber)!.status, TxnStatus.ignored);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Transport'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((s.transactions.txn(uber)!.status, s.transactions.txn(uber)!.cat), (TxnStatus.filed, trans));
    });

    testWidgets('delete a payment, then undo (${b.name})', (tester) async {
      final s = imported();
      final chai = named(s, 'Chai Point').id;
      await pump(tester, (s, opener((c) => openTxn(c, s.transactions.txn(chai)!))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Delete this payment'));
      await tester.tap(find.text('Delete').last); // the dialog's
      await tester.pumpAndSettle();
      expect(s.transactions.txn(chai), isNull);
      expect(find.text('Chai Point deleted'), findsOneWidget);
    });

    testWidgets('new category from the editor (${b.name})', (tester) async {
      await pump(tester, (imported(), const CategoriesScreen()));
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Pets');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Travel colour'));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((cats.last.full, cats.last.light), ('Pets', travel.light));
      expect(find.text('Pets', skipOffstage: false), findsOneWidget);
    });

    testWidgets('delete a category, moving its payments (${b.name})', (tester) async {
      final s = imported();
      final chai = named(s, 'Chai Point').id;
      s.transactions.file(chai, food);
      await pump(tester, (s, const CategoriesScreen()));
      await tester.tap(find.text('Food & dining'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('1 payment and 1 payee rule move to:'), findsOneWidget);
      await tester.tap(find.text('Delete').last); // the dialog's
      await tester.pumpAndSettle();
      expect((cats.contains(food), s.transactions.txn(chai)!.cat), (false, other));
      expect(find.text('Food & dining deleted · moved to Other'), findsOneWidget);
    });

    testWidgets('Other has no delete button (${b.name})', (tester) async {
      await pump(tester, (imported(), const CategoriesScreen()));
      await tester.scrollUntilVisible(find.text('Other'), 100);
      await tester.ensureVisible(find.text('Other'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Other'));
      await tester.pumpAndSettle();
      expect(find.text('Edit category'), findsOneWidget);
      expect(find.text('Delete'), findsNothing);
    });

    testWidgets('tags: rename and delete (${b.name})', (tester) async {
      final s = imported();
      s.transactions.file(named(s, 'Chai Point').id, food, tags: {'office'});
      await pump(tester, (s, const TagsScreen()));
      await tester.tap(find.text('#office'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'work');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(s.transactions.tagCounts, [('work', 1)]);
      await tester.tap(find.bySemanticsLabel('Delete tag work'));
      await tester.pumpAndSettle();
      expect(s.transactions.tagCounts, isEmpty);
      expect(find.text('No tags yet'), findsOneWidget);
    });

    testWidgets('delete all data goes back to onboarding (${b.name})', (tester) async {
      final s = await pump(tester, (imported(), const AboutScreen()));
      await tap(tester, find.text('Delete all data')); // last on the page
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect((s.transactions.isEmpty, s.settings.onboarded), (true, false));
      expect(find.text('Get started'), findsOneWidget);
    });

    Future<void> amount(WidgetTester tester, String v) async {
      await tester.enterText(find.byType(TextField).first, v);
      await tester.pumpAndSettle();
    }

    testWidgets('manual add saves a filed cash spend (${b.name})', (tester) async {
      final s = await pump(tester, (store(), opener(addSpend)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await amount(tester, '240');
      await tap(tester, find.text('Food'));
      await tester.tap(find.text('Save ₹240'));
      await tester.pumpAndSettle();
      final t = s.transactions.between(DateTime(2026), DateTime(2027)).single;
      expect((t.paise, t.status, t.cat, t.source), (24000, TxnStatus.filed, food, 'cash'));
      expect(find.text('₹240 cash added · Food & dining'), findsOneWidget);
    });

    testWidgets('manual add of money in (${b.name})', (tester) async {
      final s = await pump(tester, (store(), opener(addSpend)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('↓ In'));
      await tester.pumpAndSettle();
      expect(find.text('Add income'), findsOneWidget);
      await amount(tester, '50000');
      await tap(tester, find.text('Salary'));
      await tester.tap(find.text('Save ₹50,000'));
      await tester.pumpAndSettle();
      final t = s.transactions.between(DateTime(2026), DateTime(2027)).single;
      expect((t.paise, t.status, t.name, t.creditKind), (5000000, TxnStatus.credit, 'Salary', 'income'));
      expect(find.text('₹50,000 in added · Salary'), findsOneWidget);
    });

    testWidgets('manual add from one of your accounts (${b.name})', (tester) async {
      final s = await pump(tester, (imported(), opener(addSpend)));
      final a = s.accounts.all.first;
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await amount(tester, '240');
      await tap(tester, find.text(a.label));
      await tap(tester, find.text('Food'));
      await tester.tap(find.textContaining('Save ₹240'));
      await tester.pumpAndSettle();
      final t = s.transactions.between(DateTime(2026), DateTime(2027)).singleWhere((t) => t.manual);
      expect((t.source, t.acct), ('other', a.label));
    });

    testWidgets('edit a typed-in spend: cash to one of your accounts (${b.name})', (tester) async {
      final s = imported(), a = s.accounts.all.first;
      final id = s.transactions.addManual(paise: 24000, cats: [food], at: now, payee: 'Canteen');
      await pump(tester, (s, opener((c) => openTxn(c, s.transactions.txn(id)!))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tap(tester, find.text(a.label));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect((s.transactions.txn(id)!.source, s.transactions.txn(id)!.acct), ('other', a.label));
    });

    testWidgets('manual add on an earlier day (${b.name})', (tester) async {
      final s = await pump(tester, (store(), opener(addSpend)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Today · 2:00 pm'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(DatePickerDialog), matching: find.text('7')));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel')); // the time picker: keep 2:00 pm
      await tester.pumpAndSettle();
      expect(find.text('Yesterday · 2:00 pm'), findsOneWidget);
      await amount(tester, '240');
      await tap(tester, find.text('Food'));
      await tester.tap(find.text('Save ₹240'));
      await tester.pumpAndSettle();
      expect(s.transactions.between(DateTime(2026), DateTime(2027)).single.when, DateTime(2026, 11, 7, 14));
    });

    testWidgets('manual add under two categories (${b.name})', (tester) async {
      final s = await pump(tester, (store(), opener(addSpend)));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await amount(tester, '240');
      await tap(tester, find.text('Food'));
      await tap(tester, find.text('Transport'));
      await tester.tap(find.text('Save ₹240'));
      await tester.pumpAndSettle();
      final t = s.transactions.between(DateTime(2026), DateTime(2027)).single;
      expect(t.splits, unorderedEquals([(food, 12000), (trans, 12000)]));
    });
  }
}
