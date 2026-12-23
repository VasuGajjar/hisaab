// Payments: reading them, filing them, and everything done to one afterwards.
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:sqlite3/sqlite3.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/data/repositories/repository.dart';
import 'package:tracker/data/repositories/settings_repository.dart';
import 'package:tracker/data/services/ledger_database.dart';
import 'package:tracker/data/services/sms_parser.dart';

/// How far back a credit is matched to the payment it refunds.
const _refundWindow = Duration(days: 60);

class TransactionRepository extends Repository {
  TransactionRepository(super.database, this._settings);

  final SettingsRepository _settings;

  /// Status for a payment nobody has looked at yet.
  (String, String?) fresh(bool inflow, String? rule) => inflow
      ? ('credit', null)
      : rule != null && _settings.autoFile
          ? ('filed', rule)
          : ('needs', null);

  /// (id, display name, remembered category, is you); created on first sight.
  (int, String, String?, bool) merchant(String key, String name) {
    db.execute('INSERT INTO merchants (key, name) VALUES (?, ?) ON CONFLICT (key) DO NOTHING', [key, name]);
    final r = db.select('SELECT id, name, rule_cat, own FROM merchants WHERE key = ?', [key]).first;
    return (r['id'] as int, r['name'] as String, r['rule_cat'] as String?, r['own'] == 1);
  }

  static const _select = '''
SELECT t.*, a.bank, a.last4, a.alias, m.rule_cat, s.body AS sms_body,
  (SELECT group_concat(tag, char(31)) FROM tags WHERE txn_id = t.id) AS tag_list,
  (SELECT group_concat(cat || ':' || paise) FROM splits WHERE txn_id = t.id) AS split_list
FROM txns t
LEFT JOIN accounts a ON a.id = t.account_id
LEFT JOIN merchants m ON m.id = t.merchant_id
LEFT JOIN sms s ON s.id = t.sms_id''';

  List<Txn> _txns(String where, [List<Object?> args = const []]) =>
      [for (final r in db.select('$_select $where', args)) _txn(r)];

  Txn _txn(Row r) {
    final id = r['id'] as int, mid = r['merchant_id'] as int?;
    final status = TxnStatus.values.byName(r['status'] as String);
    final source = r['source'] as String, bank = r['bank'] as String?, body = r['sms_body'] as String?;
    final name = r['name'] as String, vpa = r['vpa'] as String;
    final needs = status == TxnStatus.needs;
    return Txn(
      id: id,
      name: name,
      paise: r['paise'] as int,
      when: DateTime.fromMillisecondsSinceEpoch(r['at'] as int),
      vpa: vpa,
      ref: r['ref'] as String,
      sender: r['sender'] as String,
      note: r['note'] as String,
      source: source,
      acct: switch (source) {
        'cash' => 'Cash',
        'other' => bank == null ? 'Other account' : accountLabel(r),
        _ => bank == null ? '' : accountLabel(r),
      },
      cat: catOf(r['cat'] as String?),
      status: status,
      inflow: r['inflow'] == 1,
      own: r['own'] == 1,
      reimb: r['reimb'] == 1,
      merchantId: mid,
      accountId: r['account_id'] as int?,
      dupOf: r['dup_of'] as int?,
      refundOf: r['refund_of'] as int?,
      creditKind: r['credit_kind'] as String?,
      sms: body == null ? null : (parseSms(body)?.marked ?? body),
      tags: {...?(r['tag_list'] as String?)?.split('\x1f')},
      splits: [
        for (final part in (r['split_list'] as String?)?.split(',') ?? const <String>[])
          (catOf(part.substring(0, part.lastIndexOf(':')))!, int.parse(part.substring(part.lastIndexOf(':') + 1))),
      ]..sort((a, b) => b.$2 - a.$2),
      newPayee: needs &&
          mid != null &&
          db.select("SELECT 1 FROM txns WHERE merchant_id = ? AND status = 'filed' AND id <> ? LIMIT 1", [mid, id]).isEmpty,
      sugg: needs ? _suggest(id, mid, '$vpa $name', r['rule_cat'] as String?) : const [],
    );
  }

  /// Up to two categories: this payee's history, its remembered rule, a
  /// guess from its name, then what you file most.
  List<Sugg> _suggest(int id, int? mid, String payee, String? rule) {
    final out = <Sugg>[];
    void add(String? key, String why) {
      final c = catOf(key);
      if (c != null && out.length < 2 && !out.any((s) => s.cat == c)) out.add(Sugg(c, why));
    }

    if (mid != null) {
      for (final r in db.select(
          "SELECT cat, COUNT(*) n FROM txns WHERE merchant_id = ? AND status = 'filed' AND id <> ? "
          'GROUP BY cat ORDER BY n DESC, MAX(at) DESC LIMIT 2',
          [mid, id])) {
        add(r['cat'] as String, '${r['n']}×');
      }
    }
    add(rule, 'saved');
    add(guessCat(payee), 'guess');
    for (final r in db.select(
        "SELECT cat FROM txns WHERE status = 'filed' AND at >= ? GROUP BY cat ORDER BY COUNT(*) DESC LIMIT 2",
        [epochMs(now().subtract(const Duration(days: 90)))])) {
      add(r['cat'] as String, 'often');
    }
    return out;
  }

  Txn? txn(int id) => _txns('WHERE t.id = ?', [id]).firstOrNull;

  /// Everything waiting on you: spends without a category first, newest
  /// first; possible duplicates and unreadable SMS last.
  List<Txn> queue() => _txns("WHERE t.status IN ('needs', 'dup', 'unread') "
      "ORDER BY CASE t.status WHEN 'needs' THEN 0 WHEN 'dup' THEN 1 ELSE 2 END, t.at DESC");

  /// Every row in [from, to), newest first.
  List<Txn> between(DateTime from, DateTime to) =>
      _txns('WHERE t.at >= ? AND t.at < ? ORDER BY t.at DESC', [epochMs(from), epochMs(to)]);

  bool get isEmpty => count('SELECT COUNT(*) FROM txns') == 0;

  DateTime? get lastCapture {
    final v = db.select("SELECT MAX(at) FROM txns WHERE source = 'sms'").first.columnAt(0) as int?;
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }

  /// Every tag, most used first.
  List<String> get tagsInUse =>
      [for (final r in db.select('SELECT tag FROM tags GROUP BY tag ORDER BY COUNT(*) DESC')) r['tag'] as String];

  /// The payment a credit probably refunds: same payee, same amount, earlier,
  /// not refunded yet.
  Txn? refundMatch(Txn t) => !t.inflow || t.merchantId == null || t.refundOf != null
      ? null
      : _txns(
          "WHERE t.merchant_id = ? AND t.inflow = 0 AND t.status IN ('needs', 'filed') AND t.paise = ? "
          'AND t.at < ? AND t.at >= ? AND NOT EXISTS (SELECT 1 FROM txns r WHERE r.refund_of = t.id) '
          'ORDER BY t.at DESC LIMIT 1',
          [t.merchantId, t.paise, epochMs(t.when), epochMs(t.when.subtract(_refundWindow))],
        ).firstOrNull;

  /// What's stored, for the privacy page.
  StoredCounts get counts => (
        txns: count('SELECT COUNT(*) FROM txns'),
        sms: count('SELECT COUNT(*) FROM sms'),
        payees: count('SELECT COUNT(*) FROM merchants'),
      );

  /// Puts [id] back as it is now: the row, its tags, its raw SMS, its
  /// payee's name and rule, and the payee's other payments waiting for a
  /// category (filing with remember files those too). For an unreadable SMS:
  /// its format, and the others in it (filling in with learn fills those).
  VoidCallback undoPoint(int id) {
    final t = db.select('SELECT * FROM txns WHERE id = ?', [id]).firstOrNull;
    if (t == null) return () {};
    final shape = t['status'] == 'unread' ? _shapeOf(id) : null;
    final format = shape == null ? null : db.select('SELECT * FROM formats WHERE shape = ?', [shape]).firstOrNull;
    final others = [
      ...db.select("SELECT * FROM txns WHERE merchant_id = ? AND status = 'needs' AND id <> ?", [t['merchant_id'], id]),
      if (shape != null)
        for (final o in _unreadLike(shape, id)) db.select('SELECT * FROM txns WHERE id = ?', [o]).first,
    ];
    final tags = [for (final r in db.select('SELECT tag FROM tags WHERE txn_id = ?', [id])) r['tag'] as String];
    final splits = db.select('SELECT * FROM splits WHERE txn_id = ?', [id]).toList();
    final sms = t['sms_id'] == null ? null : db.select('SELECT * FROM sms WHERE id = ?', [t['sms_id']]).firstOrNull;
    final m = t['merchant_id'] == null ? null : db.select('SELECT * FROM merchants WHERE id = ?', [t['merchant_id']]).first;
    return () {
      tx(() {
        if (sms != null) upsert('sms', sms);
        if (m != null) upsert('merchants', m);
        upsert('txns', t);
        for (final o in others) {
          upsert('txns', o);
          db.execute('DELETE FROM splits WHERE txn_id = ?', [o['id']]);
        }
        if (shape != null) {
          db.execute('DELETE FROM formats WHERE shape = ?', [shape]);
          if (format != null) db.execute('INSERT INTO formats VALUES (?, ?, ?)', [shape, format['inflow'], format['name']]);
        }
        _setTags(id, tags);
        db.execute('DELETE FROM splits WHERE txn_id = ?', [id]);
        for (final s in splits) {
          insert('splits', s);
        }
      });
      notify();
    };
  }

  void _setTags(int id, Iterable<String> tags) {
    db.execute('DELETE FROM tags WHERE txn_id = ?', [id]);
    for (final tag in tags) {
      db.execute('INSERT INTO tags VALUES (?, ?)', [id, tag]);
    }
  }

  void _update(int id, String set, [List<Object?> args = const []]) {
    db.execute('UPDATE txns SET $set WHERE id = ?', [...args, id]);
    notify();
  }

  /// Files a spend under one category (undoing any split). [remember] makes
  /// [cat] this payee's 1-tap action and files their other payments still
  /// waiting for a category; false forgets it. Null fields stay as they are.
  /// Returns how many other payments were filed.
  int file(int id, Cat cat, {bool remember = true, String? note, Set<String>? tags, bool? reimb}) {
    final more = tx(() {
      db.execute("UPDATE txns SET status = 'filed', cat = ? WHERE id = ?", [cat.key, id]);
      db.execute('DELETE FROM splits WHERE txn_id = ?', [id]);
      _details(id, note, tags, reimb);
      db.execute('UPDATE merchants SET rule_cat = ? WHERE id = (SELECT merchant_id FROM txns WHERE id = ?)',
          [remember ? cat.key : null, id]);
      if (!remember) return 0;
      db.execute(
          "UPDATE txns SET status = 'filed', cat = ? WHERE status = 'needs' "
          'AND merchant_id = (SELECT merchant_id FROM txns WHERE id = ?)',
          [cat.key, id]);
      return db.updatedRows;
    });
    notify();
    return more;
  }

  /// Back to waiting for a category: a notification's Undo. [rule] is the
  /// payee's rule as it was before the filing.
  void unfile(int id, {String? rule}) {
    tx(() {
      db.execute("UPDATE txns SET status = 'needs', cat = NULL WHERE id = ? AND status = 'filed'", [id]);
      db.execute('DELETE FROM splits WHERE txn_id = ?', [id]);
      db.execute('UPDATE merchants SET rule_cat = ? WHERE id = (SELECT merchant_id FROM txns WHERE id = ?)', [rule, id]);
    });
    notify();
  }

  /// Files a spend across categories. [parts] are (category, paise) and
  /// must add up to the payment; a single part is plain filing. The payee's
  /// rule is left alone: a rule is one category.
  void split(int id, List<(Cat, int)> parts, {String? note, Set<String>? tags, bool? reimb}) {
    final paise = count('SELECT paise FROM txns WHERE id = ?', [id]);
    if (parts.isEmpty ||
        parts.any((p) => p.$2 <= 0) ||
        parts.map((p) => p.$1).toSet().length != parts.length ||
        parts.fold(0, (s, p) => s + p.$2) != paise) {
      throw ArgumentError('Shares must be positive, one per category, and add up to $paise paise');
    }
    final main = parts.reduce((a, b) => b.$2 > a.$2 ? b : a).$1;
    tx(() {
      db.execute("UPDATE txns SET status = 'filed', cat = ? WHERE id = ?", [main.key, id]);
      db.execute('DELETE FROM splits WHERE txn_id = ?', [id]);
      if (parts.length > 1) {
        for (final (c, p) in parts) {
          insert('splits', {'txn_id': id, 'cat': c.key, 'paise': p});
        }
      }
      _details(id, note, tags, reimb);
    });
    notify();
  }

  /// Files a spend under every category in [cs], the payment shared equally
  /// (the first takes the odd paise). One category is [file]; several leave
  /// the payee's rule alone, as [split] does. Returns how many other
  /// payments [file] filed.
  int fileAll(int id, List<Cat> cs, {bool remember = true, String? note, Set<String>? tags, bool? reimb}) {
    if (cs.length == 1) return file(id, cs.single, remember: remember, note: note, tags: tags, reimb: reimb);
    final paise = count('SELECT paise FROM txns WHERE id = ?', [id]);
    // ponytail: under a paisa a share, the extra categories are dropped.
    final n = math.min(cs.length, paise);
    split(id, [for (var i = 0; i < n; i++) (cs[i], paise ~/ n + (i == 0 ? paise % n : 0))],
        note: note, tags: tags, reimb: reimb);
    return 0;
  }

  /// Note, tags and reimbursable, keeping the category or split as it is.
  void saveDetails(int id, {String? note, Set<String>? tags, bool? reimb}) {
    tx(() => _details(id, note, tags, reimb));
    notify();
  }

  void _details(int id, String? note, Set<String>? tags, bool? reimb) {
    db.execute('UPDATE txns SET note = COALESCE(?, note), reimb = COALESCE(?, reimb) WHERE id = ?',
        [note?.trim(), reimb == null ? null : (reimb ? 1 : 0), id]);
    if (tags != null) _setTags(id, tags);
  }

  /// Not an expense, or a credit that isn't income: kept, never counted.
  void ignore(int id) => _update(id, "status = 'ignored'");

  /// Corrects the payee, for this row and every later one from them.
  void rename(int id, String name) {
    name = name.trim();
    if (name.isEmpty) return;
    tx(() {
      db.execute('UPDATE txns SET name = ? WHERE id = ?', [name, id]);
      db.execute('UPDATE merchants SET name = ? WHERE id = (SELECT merchant_id FROM txns WHERE id = ?)', [name, id]);
    });
    notify();
  }

  /// Same payment, twice: drop the second SMS's row; the first stays the source.
  void mergeDup(int id) {
    db.execute("DELETE FROM txns WHERE id = ? AND status = 'dup'", [id]);
    notify();
  }

  /// Two real payments after all.
  void keepBoth(int id) {
    final r = db.select('SELECT t.inflow, t.own, m.rule_cat FROM txns t LEFT JOIN merchants m ON m.id = t.merchant_id '
        'WHERE t.id = ?', [id]).firstOrNull;
    if (r == null) return;
    final (status, cat) = r['own'] == 1 ? ('ignored', null) : fresh(r['inflow'] == 1, r['rule_cat'] as String?);
    _update(id, 'status = ?, cat = ?, dup_of = NULL', [status, cat]);
  }

  /// Links a credit to the payment it refunds; totals net it out.
  void linkRefund(int id, int paymentId) => _update(id, "refund_of = ?, credit_kind = 'refund'", [paymentId]);

  /// moneyBack (a split or repayment) or income.
  void explainCredit(int id, String kind) => _update(id, 'credit_kind = ?, refund_of = NULL', [kind]);

  /// The gaps the parser left in an unreadable SMS. Several [cats] share
  /// the payment equally. [learn]: SMS in this format are read this way from
  /// now on, and the unreadable ones waiting now are filled in the same.
  /// Returns how many of those.
  int fillUnread(int id, {required bool out, required String name, List<Cat> cats = const [], bool learn = false}) {
    name = name.trim();
    final ids = tx(() {
      final shape = learn ? _shapeOf(id) : null;
      if (shape != null) db.execute('INSERT OR REPLACE INTO formats VALUES (?, ?, ?)', [shape, out ? 0 : 1, name]);
      final ids = [id, if (shape != null) ..._unreadLike(shape, id)];
      final (mid, _, _, _) = merchant('name:${name.toLowerCase()}', name);
      for (final i in ids) {
        db.execute('UPDATE txns SET status = ?, inflow = ?, name = ?, cat = ?, merchant_id = ? WHERE id = ?', [
          out ? (cats.isEmpty ? 'needs' : 'filed') : 'credit',
          out ? 0 : 1,
          name,
          out ? cats.firstOrNull?.key : null,
          mid,
          i,
        ]);
      }
      return ids;
    });
    if (out && cats.length > 1) {
      for (final i in ids) {
        fileAll(i, cats);
      }
    }
    notify();
    return ids.length - 1;
  }

  /// The smsShape of [id]'s SMS; null once the raw SMS is gone.
  String? _shapeOf(int id) {
    final body = db.select('SELECT s.body FROM txns t JOIN sms s ON s.id = t.sms_id WHERE t.id = ?', [id]).firstOrNull;
    return body == null ? null : smsShape(body['body'] as String);
  }

  /// Unreadable rows other than [id] whose SMS has [shape].
  // ponytail: shapes every unread SMS in Dart; there are only ever a handful.
  List<int> _unreadLike(String shape, int id) => [
        for (final r in db.select(
            "SELECT t.id, s.body FROM txns t JOIN sms s ON s.id = t.sms_id WHERE t.status = 'unread' AND t.id <> ?", [id]))
          if (smsShape(r['body'] as String) == shape) r['id'] as int,
      ];

  /// Deletes a row and its raw SMS. The SMS stays marked as read, so the next
  /// look at the inbox doesn't bring it back.
  void deleteTxn(int id) {
    tx(() {
      final sms = db.select('SELECT sms_id FROM txns WHERE id = ?', [id]).firstOrNull?['sms_id'];
      db.execute('DELETE FROM txns WHERE id = ?', [id]);
      if (sms != null) db.execute('DELETE FROM sms WHERE id = ? AND NOT EXISTS (SELECT 1 FROM txns WHERE sms_id = ?)', [sms, sms]);
    });
    notify();
  }

  /// A cash or account spend, typed in (a UPI payment the bank sent no SMS
  /// for). [account]: which of yours, if known. Filed as entered; several
  /// [cats] share it equally. Named after [payee], else the note, else the category.
  /// [income]: money in instead, explained as its kind (income, moneyBack or
  /// refund) and named after [payee], else its label.
  // ponytail: not matched against SMS; one that turns up late is a second entry.
  int addManual(
      {required int paise,
      List<Cat> cats = const [],
      required DateTime at,
      bool cash = true,
      int? account,
      String note = '',
      String payee = '',
      (String kind, String label)? income}) {
    if (income == null && cats.isEmpty) throw ArgumentError('A spend needs a category');
    final fallback = income?.$2 ?? (note.trim().isEmpty ? cats.first.full : note.trim());
    final id = insert('txns', {
      'status': income == null ? 'filed' : 'credit',
      'paise': paise,
      'at': epochMs(at),
      'name': payee.trim().isNotEmpty ? payee.trim() : fallback,
      'note': payee.trim().isNotEmpty || income != null ? note.trim() : '',
      'cat': income == null ? cats.first.key : null,
      'inflow': income == null ? 0 : 1,
      'credit_kind': income?.$1,
      'source': cash ? 'cash' : 'other',
      'account_id': cash ? null : account,
    });
    if (income == null && cats.length > 1) fileAll(id, cats);
    notify();
    return id;
  }

  /// Every tag with how many payments carry it, most used first.
  List<(String, int)> get tagCounts => [
        for (final r in db.select('SELECT tag, COUNT(*) n FROM tags GROUP BY tag ORDER BY n DESC, tag'))
          (r['tag'] as String, r['n'] as int),
      ];

  /// Takes [tag] off every payment.
  void deleteTag(String tag) {
    db.execute('DELETE FROM tags WHERE tag = ?', [tag]);
    notify();
  }

  /// Renames [from] on every payment; into a tag a payment has already, the two merge.
  void renameTag(String from, String to) {
    to = to.trim().toLowerCase();
    if (to.isEmpty || to == from) return;
    tx(() {
      db.execute('UPDATE OR IGNORE tags SET tag = ? WHERE tag = ?', [to, from]);
      db.execute('DELETE FROM tags WHERE tag = ?', [from]);
    });
    notify();
  }

  /// A typed-in spend, paid in cash or from [account] (null = not listed).
  /// SMS payments keep the account their SMS named.
  void setPaidWith(int id, {required bool cash, int? account}) {
    db.execute("UPDATE txns SET source = ?, account_id = ? WHERE id = ? AND source <> 'sms'",
        [cash ? 'cash' : 'other', cash ? null : account, id]);
    notify();
  }
}
