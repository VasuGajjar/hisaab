// What the app is built from: one ledger database, the repositories over it,
// and the Android side. Opened once at launch; the background entry points
// (SMS received, check-in alarm, notification button) open their own.
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:tracker/data/repositories/account_repository.dart';
import 'package:tracker/data/repositories/backup_repository.dart';
import 'package:tracker/data/repositories/capture_repository.dart';
import 'package:tracker/data/repositories/category_repository.dart';
import 'package:tracker/data/repositories/settings_repository.dart';
import 'package:tracker/data/repositories/transaction_repository.dart';
import 'package:tracker/data/services/ledger_database.dart';
import 'package:tracker/data/services/platform_service.dart';

class Ledger {
  /// Over an open sqlite database: upgrades it, then reads categories and currency.
  Ledger(Database db, {DateTime Function()? clock, PlatformService? platform})
      : this._(LedgerDatabase(db, clock: clock), platform ?? PlatformService());

  Ledger._(this.database, this.platform) {
    categories.load();
    settings.loadCurrency();
    settings.purgeRaw();
  }

  /// A file in WAL mode, as on the phone.
  factory Ledger.open(String path, {PlatformService? platform}) {
    final l = LedgerDatabase.open(path);
    return Ledger._(l, platform ?? PlatformService());
  }

  factory Ledger.memory({DateTime Function()? clock, PlatformService? platform}) =>
      Ledger._(LedgerDatabase.memory(clock: clock), platform ?? PlatformService());

  /// The ledger in the app's own folder.
  static Future<Ledger> openDefault() async => Ledger.open('${(await getApplicationSupportDirectory()).path}/hisaab.db');

  final LedgerDatabase database;
  final PlatformService platform;

  late final settings = SettingsRepository(database, platform);
  late final categories = CategoryRepository(database);
  late final accounts = AccountRepository(database);
  late final transactions = TransactionRepository(database, settings);
  late final capture = CaptureRepository(
    database,
    platform: platform,
    settings: settings,
    accounts: accounts,
    transactions: transactions,
    categories: categories,
  );
  late final backup = BackupRepository(
    database,
    transactions: transactions,
    categories: categories,
    settings: settings,
    capture: capture,
    platform: platform,
  );

  /// Shortcuts for the pieces of the database tests and screens reach for.
  Database get db => database.db;
  DateTime Function() get now => database.now;

  void dispose() => database.close();
}

// ponytail: until the screens move to cubits, they read the ledger from here
// and rebuild on any change. Goes when the last screen has its cubit.
class _Changes extends ChangeNotifier {
  _Changes(Ledger l) {
    l.database.changes.listen((_) => notifyListeners());
  }
}

class LedgerScope extends InheritedNotifier<ChangeNotifier> {
  LedgerScope({super.key, required this.ledger, required super.child}) : super(notifier: _Changes(ledger));
  final Ledger ledger;
}

extension LedgerContext on BuildContext {
  Ledger get ledger => dependOnInheritedWidgetOfExactType<LedgerScope>()!.ledger;
}

/// Puts the ledger above [child]: every repository, for the routes to hand to
/// their cubits (`context.read<TransactionRepository>()`), and, until the
/// last screen has a cubit, the ledger itself.
Widget provideLedger(Ledger ledger, {required Widget child}) => MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: ledger.settings),
        RepositoryProvider.value(value: ledger.categories),
        RepositoryProvider.value(value: ledger.accounts),
        RepositoryProvider.value(value: ledger.transactions),
        RepositoryProvider.value(value: ledger.capture),
        RepositoryProvider.value(value: ledger.backup),
      ],
      child: LedgerScope(ledger: ledger, child: child),
    );
