// Categories: the built-in set, the user's own order and colours.
import 'package:flutter/material.dart';

/// A category. Equal by [key]: a renamed one is still the same category.
class Cat {
  const Cat(this.key, this.short, this.full, this.light, this.dark);

  final String key, short, full;

  /// Its dot and chart colour, in each theme.
  final Color light, dark;

  Color of(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? dark : light;

  @override
  bool operator ==(Object other) => other is Cat && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

const food = Cat('food', 'Food', 'Food & dining', Color(0xFFD9661F), Color(0xFFF2914F));
const groc = Cat('groc', 'Groceries', 'Groceries', Color(0xFF5E8F1C), Color(0xFF9CCB5A));
const trans = Cat('trans', 'Transport', 'Transport', Color(0xFF2F6FD6), Color(0xFF79A8F5));
const shop = Cat('shop', 'Shopping', 'Shopping', Color(0xFFC2458F), Color(0xFFEE85C2));
const bills = Cat('bills', 'Bills', 'Bills & utilities', Color(0xFFB08A00), Color(0xFFE2C04A));
const home = Cat('home', 'Home', 'Rent & home', Color(0xFF8D5B3B), Color(0xFFC99A78));
const health = Cat('health', 'Health', 'Health', Color(0xFFD23F48), Color(0xFFFF8C93));
const fun = Cat('fun', 'Fun', 'Entertainment', Color(0xFF7A55D6), Color(0xFFB39BFF));
const travel = Cat('travel', 'Travel', 'Travel', Color(0xFF0F8C92), Color(0xFF5CC9CF));
const edu = Cat('edu', 'Education', 'Education', Color(0xFF2E8A55), Color(0xFF6CCB8F));
const other = Cat('other', 'Other', 'Other', Color(0xFF787E90), Color(0xFFA4AABB));

/// The built-in categories; their colours are also the palette new ones pick from.
const builtInCats = [food, groc, trans, shop, bills, home, health, fun, travel, edu, other];

/// Category filter keys for "no category yet" and "money in".
const uncKey = '_unc', incKey = '_inc';

/// The categories in the user's order, as renamed and added.
/// CategoryRepository reloads it from the database.
// ponytail: a global the repository writes; cubits hand it to their widgets.
List<Cat> cats = builtInCats;

/// A stored category key → its category; unknown keys read as Other.
Cat? catOf(String? key) =>
    key == null ? null : cats.firstWhere((c) => c.key == key, orElse: () => cats.firstWhere((c) => c.key == 'other', orElse: () => other));

/// A payee whose payments file themselves under [cat], and how many it has.
typedef Rule = ({int id, String name, Cat cat, int count});

/// What is filed under a category: payments (whole or a share) and payee rules.
typedef CatUsage = ({int payments, int rules});
