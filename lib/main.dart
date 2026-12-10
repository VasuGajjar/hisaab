import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/material.dart';
import 'package:tracker/config/dependencies.dart';
import 'package:tracker/screens/entry.dart';
import 'package:tracker/screens/home.dart';
import 'package:tracker/screens/onboarding.dart';
import 'package:tracker/ui/core/themes/theme.dart';

final _nav = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final ledger = await Ledger.openDefault();
  ledger.capture.start(open: (route) {
    // 'txn:<id>': a capture notification's payment, on the Entry screen.
    final ctx = _nav.currentState?.overlay?.context;
    if (ctx == null) return;
    final txn = route.startsWith('txn:') ? ledger.transactions.txn(int.tryParse(route.substring(4)) ?? 0) : null;
    if (txn != null) {
      openTxn(ctx, txn);
    } else if (route == 'review') {
      openQueue(ctx);
    } else if (route == 'add') {
      addSpend(ctx);
    }
  });
  runApp(HisaabApp(ledger));
}

/// Runs [job] on the ledger with no UI, for Android code that starts Dart
/// in the background (SmsReceiver.kt, Reminder.kt).
Future<void> _headless(Future<void> Function(Ledger) job) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized(); // plugins aren't registered for entry points other than main
  final ledger = await Ledger.openDefault();
  try {
    await job(ledger);
  } finally {
    ledger.dispose();
  }
}

/// An SMS arrived while the app was closed.
@pragma('vm:entry-point')
Future<void> captureMain() => _headless((l) => l.capture.captureOne());

/// The daily check-in alarm went off.
@pragma('vm:entry-point')
Future<void> reminderMain() => _headless((l) => l.capture.postReminder());

/// A capture notification's button, tapped while the app was closed.
@pragma('vm:entry-point')
Future<void> actionMain() => _headless((l) => l.capture.actionOne());

class HisaabApp extends StatelessWidget {
  HisaabApp(this.ledger, {super.key})
      : home = ledger.settings.onboarded ? const HomeScreen() : const OnboardingScreen();
  final Ledger ledger;

  /// Picked once at launch; onboarding moves on to Home by itself.
  final Widget home;

  @override
  Widget build(BuildContext context) => LedgerScope(
        ledger: ledger,
        child: MaterialApp(
          navigatorKey: _nav,
          title: 'Hisaab',
          debugShowCheckedModeBanner: false,
          scrollBehavior: const HisaabScroll(),
          theme: hisaabTheme(Brightness.light),
          darkTheme: hisaabTheme(Brightness.dark),
          home: home,
        ),
      );
}
