// Onboarding: five steps (value → SMS rationale → notifications → reminder
// time → banks) and what they gather before the ledger is opened.
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tracker/data/models/sms.dart';
import 'package:tracker/data/repositories/account_repository.dart';
import 'package:tracker/data/repositories/backup_repository.dart';
import 'package:tracker/data/repositories/capture_repository.dart';
import 'package:tracker/data/repositories/settings_repository.dart';
import 'package:tracker/data/services/sms_parser.dart';
import 'package:tracker/utils/format.dart';

class OnboardingState {
  const OnboardingState({
    required this.now,
    this.step = 0,
    this.time = const TimeOfDay(hour: 21, minute: 30),
    this.fromToday = true,
    this.notify = false,
    this.inbox = const [],
    this.found = const [],
    this.off = const {},
  });

  static const steps = 5;

  /// The reminder times offered; anything else is "Custom".
  static const presets = [
    TimeOfDay(hour: 20, minute: 30),
    TimeOfDay(hour: 21, minute: 30),
    TimeOfDay(hour: 22, minute: 30),
  ];

  final DateTime now;
  final int step;

  /// When the daily check-in comes.
  final TimeOfDay time;

  /// Track from today, or import this month's payments too.
  final bool fromToday;

  /// Notification access was given.
  final bool notify;

  /// The SMS read from the inbox, and the banks found in them.
  final List<Sms> inbox;
  final List<Found> found;

  /// Names of the banks found that are switched off.
  final Set<String> off;

  String get timeLabel => hm12(time.hour, time.minute);
  bool get customTime => !presets.contains(time);

  /// How many banks (not just their wallets) were found.
  int get banks => found.where((f) => !f.bank.dupOnly).length;

  /// How many payments this month's SMS hold.
  int get importable => paymentsSince(inbox, monthStart(now));

  OnboardingState copyWith({
    int? step,
    TimeOfDay? time,
    bool? fromToday,
    bool? notify,
    List<Sms>? inbox,
    List<Found>? found,
    Set<String>? off,
  }) => OnboardingState(
    now: now,
    step: step ?? this.step,
    time: time ?? this.time,
    fromToday: fromToday ?? this.fromToday,
    notify: notify ?? this.notify,
    inbox: inbox ?? this.inbox,
    found: found ?? this.found,
    off: off ?? this.off,
  );
}

class OnboardingCubit extends Cubit<OnboardingState> {
  OnboardingCubit(this._settings, this._capture, this._accounts, this._backup)
    : super(OnboardingState(now: _settings.now()));

  final SettingsRepository _settings;
  final CaptureRepository _capture;
  final AccountRepository _accounts;
  final BackupRepository _backup;

  void next() => emit(state.copyWith(step: state.step + 1));
  void back() => emit(state.copyWith(step: state.step - 1));
  void setTime(TimeOfDay t) => emit(state.copyWith(time: t));
  void setFromToday(bool v) => emit(state.copyWith(fromToday: v));

  /// Switches a bank found in the SMS on or off.
  void setBankOn(String name, bool on) =>
      emit(state.copyWith(off: on ? ({...state.off}..remove(name)) : {...state.off, name}));

  /// Asks for SMS access, reads the last 90 days and moves on. false: refused.
  Future<bool> allowSms() async {
    final scan = await _capture.scanForOnboarding();
    if (isClosed || scan == null) return false;
    emit(state.copyWith(inbox: scan.inbox, found: scan.found, step: state.step + 1));
    return true;
  }

  /// Asks for notification access, then moves on.
  Future<void> allowNotifications() async {
    final ok = await _settings.requestNotifications();
    if (!isClosed) emit(state.copyWith(notify: ok, step: state.step + 1));
  }

  /// Saves the check-in time and moves on. Without notification access the
  /// check-in can't show; Settings turns it on later.
  void saveReminder() {
    _settings
      ..reminderAt = state.time
      ..reminderOn = state.notify;
    next();
  }

  /// Opens the ledger: the banks found, then the inbox from today or this month.
  /// [sms] false: SMS access was refused; the dashboard then offers "Turn on".
  void finish({required bool sms}) {
    final now = _settings.now();
    _capture.finishOnboarding(
      sms: sms,
      since: sms && !state.fromToday ? monthStart(now) : now,
      found: state.found,
      off: state.off,
      inbox: state.inbox,
    );
  }

  void addBank(String name, String words) => _accounts.addBank(name, words);

  /// Replaces everything with a backup file; see [BackupRepository.importBackup].
  Future<({bool imported, String? error})> importBackup() => _backup.importBackup();
}
