// Getting the whole ledger out (CSV, a backup file) and back in, or wiping it.
import 'package:sqlite3/sqlite3.dart';
import 'package:tracker/data/repositories/category_repository.dart';
import 'package:tracker/data/repositories/repository.dart';
import 'package:tracker/data/repositories/settings_repository.dart';
import 'package:tracker/data/repositories/transaction_repository.dart';
import 'package:tracker/data/services/ledger_database.dart';

class BackupRepository extends Repository {
  BackupRepository(
    super.database, {
    required this.transactions,
    required this.categories,
    required this.settings,
  });

  final TransactionRepository transactions;
  final CategoryRepository categories;
  final SettingsRepository settings;

  /// Every row in [from, to) as CSV, oldest first.
  String csv(DateTime from, DateTime to) {
    String cell(Object? v) {
      final s = '${v ?? ''}';
      return RegExp(r'[",\n\r]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
    }

    final rows = [
      ['Date', 'Time', 'Payee', 'Amount', 'Direction', 'Status', 'Category', 'Note', 'Tags', 'Account', 'UPI ID', 'UPI Ref', 'Source'],
      for (final t in transactions.between(from, to).reversed)
        [
          '${t.when.year}-${t.when.month.toString().padLeft(2, '0')}-${t.when.day.toString().padLeft(2, '0')}',
          '${t.when.hour.toString().padLeft(2, '0')}:${t.when.minute.toString().padLeft(2, '0')}',
          t.name,
          (t.paise / 100).toStringAsFixed(2),
          t.inflow ? 'in' : 'out',
          t.own ? 'transfer' : t.status.name,
          t.splits.length < 2 ? t.cat?.full : t.splits.map((s) => s.$1.full).join('; '),
          t.note,
          (t.tags.toList()..sort()).join(' '),
          t.acct,
          t.vpa,
          t.ref,
          t.source,
        ],
    ];
    return '${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
  }

  /// Writes the whole ledger to [path] (a new file) as a plain SQLite
  /// database, consistent even while an SMS is being filed.
  void backupTo(String path) => db.execute('VACUUM INTO ?', [path]);

  /// Replaces everything with the backup at [path], upgrading one from an
  /// older build. Throws [FormatException], changing nothing, if [path]
  /// isn't a Hisaab backup this build can read.
  Future<void> restoreFrom(String path) async {
    const notOurs = FormatException("That file isn't a Hisaab backup.");
    final Database src;
    try {
      src = sqlite3.open(path, mode: OpenMode.readOnly);
    } on SqliteException {
      throw notOurs;
    }
    try {
      final tables = {for (final r in src.select("SELECT name FROM sqlite_master WHERE type = 'table'")) r['name']};
      if (!tables.containsAll(['txns', 'settings']) || src.select('PRAGMA quick_check').first.columnAt(0) != 'ok') {
        throw notOurs;
      }
      if (src.userVersion > LedgerDatabase.version) throw const FormatException('That backup is from a newer Hisaab. Update the app first.');
      await src.backup(db, nPage: -1).drain<void>();
    } on SqliteException {
      throw notOurs; // not a database at all
    } finally {
      src.close();
    }
    database.migrate();
    categories.load();
    settings.loadCurrency();
    notify();
  }

  /// Deletes everything; the app starts over at onboarding.
  void wipe() {
    tx(() {
      for (final t in ['splits', 'tags', 'txns', 'sms', 'merchants', 'accounts', 'banks', 'settings', 'categories', 'formats']) {
        db.execute('DELETE FROM $t');
      }
      database.seedCategories();
    });
    categories.load();
    settings.loadCurrency();
    notify();
  }
}
