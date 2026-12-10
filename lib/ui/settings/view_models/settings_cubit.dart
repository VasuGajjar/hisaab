// Settings: the main list and the switches on it.
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/repositories/account_repository.dart';
import 'package:tracker/data/repositories/backup_repository.dart';
import 'package:tracker/data/repositories/category_repository.dart';
import 'package:tracker/data/repositories/settings_repository.dart';
import 'package:tracker/data/repositories/transaction_repository.dart';
import 'package:tracker/utils/format.dart';
import 'package:tracker/utils/ledger_cubit.dart';

class SettingsState {
  const SettingsState({
    required this.categories,
    required this.tags,
    required this.rules,
    required this.banksOn,
    required this.accounts,
    required this.currency,
    required this.reminderOn,
    required this.reminderAt,
    required this.autoFile,
    required this.keepRaw,
  });

  final int categories, tags, rules, banksOn;

  /// The banks you have accounts at, then Cash: "HDFC · ICICI · Cash".
  final String accounts;

  /// The chosen currency: "₹ INR".
  final String currency;
  final bool reminderOn, autoFile, keepRaw;
  final TimeOfDay reminderAt;
}

class SettingsCubit extends LedgerCubit<SettingsState> {
  SettingsCubit(this._settings, this._categories, this._accounts, this._transactions, this._backup)
    : super(_read(_settings, _categories, _accounts, _transactions), _settings.changes);

  final SettingsRepository _settings;
  final CategoryRepository _categories;
  final AccountRepository _accounts;
  final TransactionRepository _transactions;
  final BackupRepository _backup;

  static SettingsState _read(
    SettingsRepository settings,
    CategoryRepository categories,
    AccountRepository accounts,
    TransactionRepository transactions,
  ) => SettingsState(
    categories: cats.length,
    tags: transactions.tagsInUse.length,
    rules: categories.ruleCount,
    banksOn: accounts.banksOn,
    accounts: [...accounts.all.map((a) => a.bank).toSet(), 'Cash'].join(' · '),
    currency: currency.tag,
    reminderOn: settings.reminderOn,
    reminderAt: settings.reminderAt,
    autoFile: settings.autoFile,
    keepRaw: settings.keepRaw,
  );

  @override
  void reload() => emit(_read(_settings, _categories, _accounts, _transactions));

  /// Turns the daily reminder on or off. Returns why it couldn't be turned on.
  Future<String?> setReminder(bool on) async {
    if (on && !await _settings.requestNotifications()) {
      return 'Allow notifications for Hisaab in Android settings first.';
    }
    _settings.reminderOn = on;
    return null;
  }

  void setReminderAt(TimeOfDay t) => _settings.reminderAt = t;
  void setAutoFile(bool on) => _settings.autoFile = on;
  void setKeepRaw(bool on) => _settings.keepRaw = on;
  void setCurrency(Currency c) => _settings.setCurrency(c);

  /// Saves the days [start] to [end], both included, as CSV where the user
  /// picks. Returns what to tell them.
  Future<String> exportCsv(DateTime start, DateTime end) async {
    final name = 'hisaab-${ymd(start)}-to-${ymd(end)}.csv';
    final ok = await _backup.saveCsv(name, start, dayStart(end).add(const Duration(days: 1)));
    return ok ? 'Saved $name' : 'Not saved';
  }

  /// Backs everything up to a file where the user picks. Returns what to tell them.
  Future<String> backup() async {
    final name = 'hisaab-backup-${ymd(_settings.now())}.db';
    return await _backup.saveBackup(name) ? 'Backed up to $name' : 'Not saved';
  }

  /// Today, by the ledger's clock.
  DateTime get now => _settings.now();

  /// Whether there is a ledger an import would replace.
  bool get hasLedger => _settings.onboarded;

  /// Replaces everything with a backup file; see [BackupRepository.importBackup].
  Future<({bool imported, String? error})> importBackup() => _backup.importBackup();
}
