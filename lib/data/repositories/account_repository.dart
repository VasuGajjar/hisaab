// Banks, accounts, learned SMS formats and the payees that are you.
import 'package:tracker/data/models/account.dart';
import 'package:tracker/data/models/sms.dart';
import 'package:tracker/data/repositories/repository.dart';
import 'package:tracker/data/services/ledger_database.dart';
import 'package:tracker/data/services/sms_parser.dart';

class AccountRepository extends Repository {
  AccountRepository(super.database);

  /// The banks SMS are matched against: built-in ones, then ones you added.
  List<Bank> get banks => [
        ...builtInBanks,
        for (final r in db.select('SELECT name, words FROM banks WHERE words IS NOT NULL ORDER BY rowid'))
          () {
            final words = [for (final w in (r['words'] as String).split(',')) if (w.trim().isNotEmpty) w.trim()];
            return Bank(r['name'] as String, [for (final w in words) w.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '')], words);
          }(),
      ];

  /// Names of banks switched off.
  Set<String> get banksOff => {for (final r in db.select('SELECT name FROM banks WHERE enabled = 0')) r['name'] as String};

  /// Every bank SMS are matched against, whether it's read, and the
  /// accounts seen for it.
  List<BankEntry> get bankList {
    final off = banksOff;
    final added = {for (final r in db.select('SELECT name FROM banks WHERE words IS NOT NULL')) r['name'] as String};
    final seen = <String, List<String>>{};
    for (final r in db.select('SELECT bank, last4 FROM accounts ORDER BY id')) {
      seen.putIfAbsent(r['bank'] as String, () => []).add(r['last4'] as String);
    }
    return [
      for (final b in banks)
        (bank: b, on: !off.contains(b.name), added: added.contains(b.name), accounts: seen[b.name] ?? const []),
    ];
  }

  int get banksOn => banks.length - banksOff.length;

  /// Off: SMS from or naming this bank are dropped.
  void setBankOn(String name, bool on) {
    database.setBankEnabled(name, on);
    notify();
  }

  /// A bank the built-in list doesn't have, known by [words]: names in its
  /// SMS, its sender ID, or a phone number ('Saraswat, SARBNK'); the name itself
  /// when no [words] are given.
  void addBank(String name, [String words = '']) {
    name = name.trim();
    if (name.isEmpty) return;
    words = words.trim().isEmpty ? name : words.trim();
    db.execute(
      'INSERT INTO banks (name, enabled, words) VALUES (?, 1, ?) ON CONFLICT (name) DO UPDATE SET enabled = 1, words = excluded.words',
      [name, words],
    );
    notify();
  }

  /// Removes a bank you added.
  void removeBank(String name) {
    db.execute('DELETE FROM banks WHERE name = ? AND words IS NOT NULL', [name]);
    notify();
  }

  /// Every account up front, so a transfer to one whose own SMS comes later
  /// still reads as a transfer. Banks named in [off] are switched off.
  void addFound(List<Found> found, Set<String> off) {
    for (final f in found) {
      if (off.contains(f.bank.name)) database.setBankEnabled(f.bank.name, false);
      for (final l in f.accounts) {
        db.execute('INSERT OR IGNORE INTO accounts (bank, last4) VALUES (?, ?)', [f.bank.name, l]);
      }
    }
  }

  /// Accounts seen or added: "HDFC ••1111 · Salary".
  List<String> get labels => [for (final r in db.select('SELECT * FROM accounts ORDER BY id')) accountLabel(r)];

  /// Every account seen or added. They only label payments and spot
  /// transfers between your own accounts; they don't decide what's read.
  List<Account> get all => [
        for (final r in db.select('SELECT * FROM accounts ORDER BY id'))
          (
            id: r['id'] as int,
            bank: r['bank'] as String,
            last4: r['last4'] as String,
            alias: r['alias'] as String,
            label: accountLabel(r),
          ),
      ];

  /// One of yours with no bank SMS (another bank, a wallet): transfers to it
  /// stop counting as spend. Adding one that's already there names it.
  void addAccount(String bank, String last4, [String alias = '']) {
    db.execute(
      "INSERT INTO accounts (bank, last4, alias) VALUES (?, ?, ?) "
      "ON CONFLICT (bank, last4) DO UPDATE SET alias = excluded.alias WHERE excluded.alias <> ''",
      [bank.trim(), last4.trim(), alias.trim()],
    );
    notify();
  }

  /// Names an account ('' clears it), to tell two at one bank apart.
  void setAlias(int id, String alias) {
    db.execute('UPDATE accounts SET alias = ? WHERE id = ?', [alias.trim(), id]);
    notify();
  }

  /// Formats learned by filling in an unreadable SMS: its shape, which way
  /// the money goes, who it's from or to.
  List<LearnedFormat> get learnedFormats => [
        for (final r in db.select('SELECT * FROM formats ORDER BY name'))
          (shape: r['shape'] as String, inflow: r['inflow'] == 1, name: r['name'] as String),
      ];

  /// SMS in this shape go back to being unreadable until filled in again.
  void forgetFormat(String shape) {
    db.execute('DELETE FROM formats WHERE shape = ?', [shape]);
    notify();
  }

  /// Payees, most paid first. [own]: only those that are you, or only those that aren't.
  List<Payee> payees({required bool own}) => [
        for (final r in db.select('SELECT m.id, m.name, m.key, COUNT(t.id) n FROM merchants m '
            'LEFT JOIN txns t ON t.merchant_id = m.id WHERE m.own = ? GROUP BY m.id ORDER BY n DESC, m.name', [own ? 1 : 0]))
          (id: r['id'] as int, name: r['name'] as String, key: r['key'] as String, count: r['n'] as int),
      ];

  /// A payee that is you (your own UPI ID elsewhere): payments to and from
  /// it are transfers, never spend. Applies to past payments too.
  void setOwnPayee(int merchantId, bool own) {
    tx(() {
      db.execute('UPDATE merchants SET own = ? WHERE id = ?', [own ? 1 : 0, merchantId]);
      if (own) {
        db.execute("UPDATE txns SET status = 'ignored', own = 1 WHERE merchant_id = ? AND status IN ('needs', 'filed', 'credit')",
            [merchantId]);
      } else {
        db.execute(
          "UPDATE txns SET own = 0, status = CASE WHEN inflow = 1 THEN 'credit' WHEN cat IS NOT NULL THEN 'filed' ELSE 'needs' END "
          "WHERE merchant_id = ? AND own = 1 AND status = 'ignored'",
          [merchantId],
        );
      }
    });
    notify();
  }
}
