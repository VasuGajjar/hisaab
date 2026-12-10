// Categories and the payee rules that file into them.
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/repositories/repository.dart';

class CategoryRepository extends Repository {
  CategoryRepository(super.database);

  /// Reads the categories into [cats]; the rest of the app reads them there.
  void load() {
    cats = [
      for (final r in db.select('SELECT * FROM categories ORDER BY sort, rowid'))
        () {
          final style = builtInCats.firstWhere((c) => c.key == r['style'], orElse: () => other);
          return Cat(r['key'] as String, r['short'] as String, r['full'] as String, style.light, style.dark);
        }(),
    ];
  }

  /// Adds a category ([key] null) or changes one. The grid shows a short
  /// name: the first word of a long one.
  void saveCat({String? key, required String name, required Cat style}) {
    name = name.trim();
    if (name.isEmpty) return;
    final short = name.length <= 10 ? name : name.split(' ').first;
    if (key == null) {
      insert('categories', {
        'key': 'c${now().microsecondsSinceEpoch}',
        'short': short,
        'full': name,
        'style': style.key,
        'sort': count('SELECT MAX(sort) + 1 FROM categories'),
      });
    } else {
      db.execute('UPDATE categories SET short = ?, full = ?, style = ? WHERE key = ?', [short, name, style.key, key]);
    }
    load();
    notify();
  }

  /// Payments (whole or a share) and payee rules filed under [c].
  ({int payments, int rules}) catUsage(Cat c) => (
        payments: count('SELECT COUNT(*) FROM (SELECT id FROM txns WHERE cat = ? UNION SELECT txn_id FROM splits WHERE cat = ?)',
            [c.key, c.key]),
        rules: count('SELECT COUNT(*) FROM merchants WHERE rule_cat = ?', [c.key]),
      );

  /// Deletes [c]. Its payments, split shares and payee rules move to [to];
  /// a split that already has [to] merges the two shares. Other can't go:
  /// unknown categories fall back to it.
  void deleteCat(Cat c, Cat to) {
    if (c.key == 'other' || c == to) throw ArgumentError("Other stays, and a category can't move into itself");
    tx(() {
      db.execute(
        'UPDATE splits SET paise = paise + (SELECT d.paise FROM splits d WHERE d.txn_id = splits.txn_id AND d.cat = ?) '
        'WHERE cat = ? AND txn_id IN (SELECT txn_id FROM splits WHERE cat = ?)',
        [c.key, to.key, c.key],
      );
      db.execute('DELETE FROM splits WHERE cat = ? AND txn_id IN (SELECT txn_id FROM splits WHERE cat = ?)', [c.key, to.key]);
      db.execute('UPDATE splits SET cat = ? WHERE cat = ?', [to.key, c.key]);
      // A split down to one share is plain filing.
      db.execute('DELETE FROM splits WHERE txn_id IN (SELECT txn_id FROM splits GROUP BY txn_id HAVING COUNT(*) = 1)');
      db.execute('UPDATE txns SET cat = ? WHERE cat = ?', [to.key, c.key]);
      db.execute('UPDATE txns SET cat = (SELECT s.cat FROM splits s WHERE s.txn_id = txns.id ORDER BY s.paise DESC LIMIT 1) '
          'WHERE id IN (SELECT txn_id FROM splits)');
      db.execute('UPDATE merchants SET rule_cat = ? WHERE rule_cat = ?', [to.key, c.key]);
      db.execute('DELETE FROM categories WHERE key = ?', [c.key]);
    });
    load();
    notify();
  }

  /// The built-in category whose colour [c] uses, for the editor.
  String catStyle(Cat c) =>
      db.select('SELECT style FROM categories WHERE key = ?', [c.key]).first['style'] as String;

  /// Moves [c] to [index] in the list.
  void moveCat(Cat c, int index) {
    final order = [...cats]..remove(c);
    order.insert(index.clamp(0, order.length), c);
    tx(() {
      for (final (i, x) in order.indexed) {
        db.execute('UPDATE categories SET sort = ? WHERE key = ?', [i, x.key]);
      }
    });
    load();
    notify();
  }

  /// How many payees have a remembered category.
  int get ruleCount => count('SELECT COUNT(*) FROM merchants WHERE rule_cat IS NOT NULL');

  /// The remembered category of [id]'s payee.
  String? ruleOf(int id) => db.select(
      'SELECT m.rule_cat FROM txns t JOIN merchants m ON m.id = t.merchant_id WHERE t.id = ?', [id]).firstOrNull?['rule_cat'] as String?;

  /// Payees with a remembered category, most used first.
  List<({int id, String name, Cat cat, int count})> get rulesList => [
        for (final r in db.select('SELECT m.id, m.name, m.rule_cat, COUNT(t.id) n FROM merchants m '
            'LEFT JOIN txns t ON t.merchant_id = m.id WHERE m.rule_cat IS NOT NULL GROUP BY m.id ORDER BY n DESC, m.name'))
          (id: r['id'] as int, name: r['name'] as String, cat: catOf(r['rule_cat'] as String)!, count: r['n'] as int),
      ];

  /// null forgets the rule: the next payment asks again.
  void setRule(int merchantId, Cat? cat) {
    db.execute('UPDATE merchants SET rule_cat = ? WHERE id = ?', [cat?.key, merchantId]);
    notify();
  }
}
