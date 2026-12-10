// About: what's stored, the version, links, and deleting everything.
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/data/repositories/backup_repository.dart';
import 'package:tracker/data/repositories/settings_repository.dart';
import 'package:tracker/data/repositories/transaction_repository.dart';
import 'package:tracker/utils/ledger_cubit.dart';

class AboutState {
  const AboutState({required this.counts, required this.keepRaw, this.version});
  final StoredCounts counts;
  final bool keepRaw;

  /// The installed version; null until Android answers, and off Android.
  final String? version;

  AboutState withVersion(String? v) => AboutState(counts: counts, keepRaw: keepRaw, version: v);
}

class AboutCubit extends LedgerCubit<AboutState> {
  AboutCubit(this._settings, this._transactions, this._backup)
    : super(_read(_settings, _transactions), _settings.changes) {
    _settings.appVersion().then((v) {
      if (!isClosed) emit(state.withVersion(v));
    });
  }

  final SettingsRepository _settings;
  final TransactionRepository _transactions;
  final BackupRepository _backup;

  static AboutState _read(SettingsRepository settings, TransactionRepository transactions, [String? version]) =>
      AboutState(counts: transactions.counts, keepRaw: settings.keepRaw, version: version);

  @override
  void reload() => emit(_read(_settings, _transactions, state.version));

  /// Hands [url] to the browser. false: nothing took it.
  Future<bool> open(String url) => _settings.openUrl(url);

  /// Deletes everything; the app starts over at onboarding.
  void wipe() => _backup.wipe();
}
