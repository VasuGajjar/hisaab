// The SQLite ledger: its schema and migrations, and the few helpers every
// repository shares. The business rules live in the repositories.
// ponytail: synchronous sqlite3 on the UI isolate; a personal ledger is a
// few thousand rows. Move to a background isolate (drift / sqlite_async)
// if a query ever shows up in a frame.
import 'dart:async';

import 'package:sqlite3/sqlite3.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/services/sms_parser.dart';

const _schema = '''
CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL) STRICT;

-- The allowlist. dup_only: a wallet that echoes bank SMS (Amazon Pay).
CREATE TABLE senders (
  code TEXT PRIMARY KEY,
  bank TEXT NOT NULL,
  dup_only INTEGER NOT NULL DEFAULT 0,
  enabled INTEGER NOT NULL DEFAULT 1
) STRICT;

CREATE TABLE accounts (
  id INTEGER PRIMARY KEY,
  bank TEXT NOT NULL,
  last4 TEXT NOT NULL,
  tracked INTEGER NOT NULL DEFAULT 1,
  UNIQUE (bank, last4)
) STRICT;

-- key: the VPA, or 'name:<payee>' when the SMS has no VPA.
-- rule_cat: the remembered category, the 1-tap action.
CREATE TABLE merchants (
  id INTEGER PRIMARY KEY,
  key TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  rule_cat TEXT
) STRICT;

-- Raw SMS, kept 30 days (unreadable ones until filled in).
CREATE TABLE sms (
  id INTEGER PRIMARY KEY,
  sender TEXT NOT NULL,
  body TEXT NOT NULL,
  at INTEGER NOT NULL
) STRICT;
CREATE INDEX sms_at ON sms (at);

CREATE TABLE txns (
  id INTEGER PRIMARY KEY,
  status TEXT NOT NULL CHECK (status IN ('needs', 'filed', 'credit', 'ignored', 'dup', 'unread')),
  paise INTEGER NOT NULL CHECK (paise > 0),
  at INTEGER NOT NULL,
  inflow INTEGER NOT NULL DEFAULT 0,
  name TEXT NOT NULL,
  vpa TEXT NOT NULL DEFAULT '',
  ref TEXT NOT NULL DEFAULT '',
  sender TEXT NOT NULL DEFAULT '',
  cat TEXT,
  note TEXT NOT NULL DEFAULT '',
  source TEXT NOT NULL DEFAULT 'sms' CHECK (source IN ('sms', 'cash', 'other')),
  own INTEGER NOT NULL DEFAULT 0,
  reimb INTEGER NOT NULL DEFAULT 0,
  credit_kind TEXT CHECK (credit_kind IN ('refund', 'moneyBack', 'income')),
  account_id INTEGER REFERENCES accounts (id),
  merchant_id INTEGER REFERENCES merchants (id),
  sms_id INTEGER REFERENCES sms (id) ON DELETE SET NULL,
  dup_of INTEGER REFERENCES txns (id) ON DELETE CASCADE,
  refund_of INTEGER REFERENCES txns (id) ON DELETE SET NULL,
  CHECK (status <> 'filed' OR cat IS NOT NULL)
) STRICT;
CREATE INDEX txns_at ON txns (at);
CREATE INDEX txns_status ON txns (status);
CREATE INDEX txns_merchant ON txns (merchant_id);

CREATE TABLE tags (
  txn_id INTEGER NOT NULL REFERENCES txns (id) ON DELETE CASCADE,
  tag TEXT NOT NULL,
  PRIMARY KEY (txn_id, tag)
) STRICT, WITHOUT ROWID;
''';

/// v2: editable categories; payees that are you (own UPI IDs).
const _v2 = '''
CREATE TABLE categories (
  key TEXT PRIMARY KEY,
  short TEXT NOT NULL,
  full TEXT NOT NULL,
  style TEXT NOT NULL, -- the built-in category whose colours it uses
  icon TEXT NOT NULL DEFAULT '', -- dropped in v7
  sort INTEGER NOT NULL
) STRICT;
ALTER TABLE merchants ADD COLUMN own INTEGER NOT NULL DEFAULT 0;
''';

/// v3: one payment across several categories. The shares add up to the
/// payment; its own cat is the biggest share.
const _v3 = '''
CREATE TABLE splits (
  txn_id INTEGER NOT NULL REFERENCES txns (id) ON DELETE CASCADE,
  cat TEXT NOT NULL,
  paise INTEGER NOT NULL CHECK (paise > 0),
  PRIMARY KEY (txn_id, cat)
) STRICT, WITHOUT ROWID;
''';

/// v4: SMS are matched by bank (sender ID or text), not by exact sender ID
/// and account. A row per bank switched off or added; words: what an added
/// bank is known by, comma-separated (null for built-in ones).
const _v4 = '''
CREATE TABLE banks (
  name TEXT PRIMARY KEY,
  enabled INTEGER NOT NULL DEFAULT 1,
  words TEXT
) STRICT;
''';

/// v5: message formats learned by filling in an unreadable SMS. shape: its
/// smsShape; SMS with that shape are read as going out (inflow 0) or in, to
/// or from name.
const _v5 = '''
CREATE TABLE formats (shape TEXT PRIMARY KEY, inflow INTEGER NOT NULL, name TEXT NOT NULL) STRICT;
''';

/// v6: a name you give an account, to tell two at one bank apart.
const _v6 = "ALTER TABLE accounts ADD COLUMN alias TEXT NOT NULL DEFAULT '';";

/// v7: categories lose their icons; a category is a name and a colour.
const _v7 = 'ALTER TABLE categories DROP COLUMN icon;';

/// v8: which SMS were read, by [smsPrint], not their text. It outlives the
/// raw SMS (deleted, or past its 30 days), so reading the inbox again doesn't
/// bring a payment back.
const _v8 = '''
CREATE TABLE read_sms (
  print INTEGER NOT NULL,
  at INTEGER NOT NULL,
  PRIMARY KEY (print, at)
) STRICT, WITHOUT ROWID;
''';

/// "HDFC ••1111", then its name if you gave it one: "HDFC ••1111 · Salary".
/// Bank first: the Entry sheet reads the bank back as the label's first word.
String accountLabel(Row r) {
  final alias = r['alias'] as String? ?? '';
  return '${r['bank']} ••${r['last4']}${alias.isEmpty ? '' : ' · $alias'}';
}

int epochMs(DateTime d) => d.millisecondsSinceEpoch;

class LedgerDatabase {
  LedgerDatabase(this.db, {DateTime Function()? clock}) : now = clock ?? DateTime.now {
    db.execute('PRAGMA foreign_keys = ON');
    migrate();
  }

  /// WAL plus a busy timeout: an SMS arriving with the app closed is filed
  /// from a second connection.
  factory LedgerDatabase.open(String path) =>
      LedgerDatabase(sqlite3.open(path)..execute('PRAGMA journal_mode = WAL; PRAGMA busy_timeout = 5000;'));
  factory LedgerDatabase.memory({DateTime Function()? clock}) => LedgerDatabase(sqlite3.openInMemory(), clock: clock);

  /// The schema this build writes; older ledgers (and backups) are upgraded.
  static const version = 8;

  final Database db;
  final DateTime Function() now;

  // Every write ends in [notify]; cubits listening to [changes] reload.
  // Synchronous, so a listener has seen a write before the writer returns.
  final _changes = StreamController<void>.broadcast(sync: true);
  Stream<void> get changes => _changes.stream;
  void notify() => _changes.add(null);

  void close() {
    _changes.close();
    db.close();
  }

  void migrate() {
    if (db.userVersion == 0) {
      db.execute(_schema);
      db.userVersion = 1;
    }
    if (db.userVersion == 1) {
      tx(() {
        db.execute(_v2);
        seedCategories();
      });
      db.userVersion = 2;
    }
    if (db.userVersion == 2) {
      db.execute(_v3);
      db.userVersion = 3;
    }
    if (db.userVersion == 3) {
      tx(() {
        db.execute(_v4);
        final builtIn = {for (final b in builtInBanks) b.name};
        for (final r in db.select('SELECT bank, MAX(enabled) on_, group_concat(code) codes FROM senders GROUP BY bank')) {
          final name = r['bank'] as String, on = r['on_'] == 1;
          if (builtIn.contains(name)) {
            if (!on) setBankEnabled(name, false); // a bank you switched off stays off
          } else {
            insert('banks', {'name': name, 'enabled': on ? 1 : 0, 'words': r['codes']}); // one you added
          }
        }
        db.execute('DROP TABLE senders; ALTER TABLE accounts DROP COLUMN tracked;');
      });
      db.userVersion = 4;
    }
    if (db.userVersion == 4) {
      db.execute(_v5);
      db.userVersion = 5;
    }
    if (db.userVersion == 5) {
      db.execute(_v6);
      db.userVersion = 6;
    }
    if (db.userVersion == 6) {
      db.execute(_v7);
      db.userVersion = 7;
    }
    if (db.userVersion == 7) {
      tx(() {
        db.execute(_v8);
        for (final r in db.select('SELECT sender, body, at FROM sms')) {
          markRead(r['sender'] as String, r['body'] as String, r['at'] as int);
        }
      });
      db.userVersion = 8;
    }
  }

  void seedCategories() {
    for (final (i, c) in builtInCats.indexed) {
      insert('categories', {'key': c.key, 'short': c.short, 'full': c.full, 'style': c.key, 'sort': i});
    }
  }

  /// Switches a bank on or off, without telling anyone.
  void setBankEnabled(String name, bool on) => db.execute(
      'INSERT INTO banks (name, enabled) VALUES (?, ?) ON CONFLICT (name) DO UPDATE SET enabled = excluded.enabled',
      [name, on ? 1 : 0]);

  /// Remembers that an SMS was read, whatever becomes of its text.
  void markRead(String sender, String body, int at) =>
      db.execute('INSERT OR IGNORE INTO read_sms VALUES (?, ?)', [smsPrint(sender, body), at]);

  T tx<T>(T Function() body) {
    db.execute('SAVEPOINT tx');
    try {
      final r = body();
      db.execute('RELEASE tx');
      return r;
    } catch (_) {
      db.execute('ROLLBACK TO tx');
      db.execute('RELEASE tx');
      rethrow;
    }
  }

  int insert(String table, Map<String, Object?> row) {
    db.execute(
      'INSERT INTO $table (${row.keys.join(', ')}) VALUES (${List.filled(row.length, '?').join(', ')})',
      [...row.values],
    );
    return db.lastInsertRowId;
  }

  void upsert(String table, Map<String, Object?> row) => db.execute(
        'INSERT INTO $table (${row.keys.join(', ')}) VALUES (${List.filled(row.length, '?').join(', ')}) '
        'ON CONFLICT (id) DO UPDATE SET ${row.keys.map((c) => '$c = excluded.$c').join(', ')}',
        [...row.values],
      );

  int count(String sql, [List<Object?> args = const []]) => db.select(sql, args).first.columnAt(0) as int? ?? 0;

  String? getSetting(String key) => db.select('SELECT value FROM settings WHERE key = ?', [key]).firstOrNull?['value'] as String?;

  void putSetting(String key, Object value) => db.execute(
      'INSERT INTO settings VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value', [key, '$value']);
}
