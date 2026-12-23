// The dashboard: this month's money out and in, what's waiting on you, and
// the payments day by day.
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:tracker/data/models/summary.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/data/repositories/account_repository.dart';
import 'package:tracker/data/repositories/capture_repository.dart';
import 'package:tracker/data/repositories/settings_repository.dart';
import 'package:tracker/data/repositories/transaction_repository.dart';
import 'package:tracker/utils/format.dart';
import 'package:tracker/utils/ledger_cubit.dart';

class DashboardState {
  const DashboardState({
    required this.now,
    required this.rows,
    required this.summary,
    required this.queue,
    required this.isEmpty,
    required this.smsOn,
    required this.lastCapture,
    required this.accounts,
    required this.reminderOn,
    required this.reminderAt,
    this.tab = 0,
  });

  final DateTime now;

  /// This month's payments, newest first, and what they add up to.
  final List<Txn> rows;
  final Summary summary;

  /// Everything waiting on you.
  final List<Txn> queue;

  /// No payment in the ledger at all.
  final bool isEmpty;
  final bool smsOn, reminderOn;
  final DateTime? lastCapture;

  /// Accounts seen or added: "HDFC ••1111 · Salary".
  final List<String> accounts;
  final TimeOfDay reminderAt;

  /// 0 = Activity, 1 = Categories.
  final int tab;

  /// How much is waiting on you.
  int get pending => queue.fold(0, (sum, t) => sum + t.paise);

  DashboardState withTab(int tab) => DashboardState(
    now: now,
    rows: rows,
    summary: summary,
    queue: queue,
    isEmpty: isEmpty,
    smsOn: smsOn,
    lastCapture: lastCapture,
    accounts: accounts,
    reminderOn: reminderOn,
    reminderAt: reminderAt,
    tab: tab,
  );
}

class DashboardCubit extends LedgerCubit<DashboardState> {
  DashboardCubit(this._transactions, this._settings, this._accounts, this._capture)
      : super(_read(_transactions, _settings, _accounts), _transactions.changes);

  final TransactionRepository _transactions;
  final SettingsRepository _settings;
  final AccountRepository _accounts;
  final CaptureRepository _capture;

  static DashboardState _read(
    TransactionRepository transactions,
    SettingsRepository settings,
    AccountRepository accounts, [
    int tab = 0,
  ]) {
    final now = transactions.now();
    final rows = transactions.between(monthStart(now), nextMonth(now));
    return DashboardState(
      now: now,
      rows: rows,
      summary: Summary(rows, transactions.txn),
      queue: transactions.queue(),
      isEmpty: transactions.isEmpty,
      smsOn: settings.smsOn,
      lastCapture: transactions.lastCapture,
      accounts: accounts.labels,
      reminderOn: settings.reminderOn,
      reminderAt: settings.reminderAt,
      tab: tab,
    );
  }

  @override
  void reload() => emit(_read(_transactions, _settings, _accounts, state.tab));

  void setTab(int tab) => emit(state.withTab(tab));

  /// A sideways fling at [velocity] (negative: leftwards) moves to the other tab.
  void fling(double velocity) {
    final to = (state.tab + (velocity < 0 ? 1 : -1)).clamp(0, 1);
    if (velocity.abs() > 250 && to != state.tab) setTab(to);
  }

  /// Turns SMS capture back on. Returns what to tell the user if access was refused.
  Future<String?> turnOnSms() async => await _capture.enableSms()
      ? null
      : 'Allow SMS for Hisaab in Android settings, then tap Turn on again.';
}
