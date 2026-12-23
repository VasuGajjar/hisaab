// What every repository shares: the ledger database, its clock, and the one
// change signal. A change in one repository often rewrites another's rows
// (deleting a category refiles its payments), so there is a single stream.
import 'package:sqlite3/sqlite3.dart';
import 'package:tracker/data/services/ledger_database.dart';

abstract class Repository {
  Repository(this.database);

  final LedgerDatabase database;

  Database get db => database.db;
  DateTime Function() get now => database.now;

  /// Fires after every write, from any repository.
  Stream<void> get changes => database.changes;
  void notify() => database.notify();

  T tx<T>(T Function() body) => database.tx(body);
  int insert(String table, Map<String, Object?> row) => database.insert(table, row);
  void upsert(String table, Map<String, Object?> row) => database.upsert(table, row);
  int count(String sql, [List<Object?> args = const []]) => database.count(sql, args);

  String? getSetting(String key) => database.getSetting(key);
  void putSetting(String key, Object value) => database.putSetting(key, value);

  /// Writes a setting and tells listeners.
  void setSetting(String key, Object value) {
    putSetting(key, value);
    notify();
  }
}
