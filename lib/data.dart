// Categories and the transaction model. Rows come from store.dart.
import 'package:flutter/material.dart';

import 'format.dart';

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

/// The categories in the user's order, as renamed and added. The store
/// reloads it from the database.
// ponytail: a global the store writes; widgets read it on their next build.
List<Cat> cats = builtInCats;

/// A stored category key → its category; unknown keys read as Other.
Cat? catOf(String? key) =>
    key == null ? null : cats.firstWhere((c) => c.key == key, orElse: () => cats.firstWhere((c) => c.key == 'other', orElse: () => other));

/// needs = a spend without a category; credit = money in; ignored = not
/// counted; dup = maybe a second SMS for one payment; unread = the parser
/// found an amount but not who or which way.
enum TxnStatus { needs, filed, credit, ignored, dup, unread }

class Sugg {
  const Sugg(this.cat, this.why);
  final Cat cat;
  final String why;
}

class Txn {
  const Txn({
    required this.name,
    required this.paise,
    required this.when,
    this.id = 0,
    this.vpa = '',
    this.acct = '',
    this.sender = '',
    this.ref = '',
    this.note = '',
    this.source = 'sms',
    this.cat,
    this.status = TxnStatus.filed,
    this.inflow = false,
    this.own = false,
    this.reimb = false,
    this.newPayee = false,
    this.merchantId,
    this.accountId,
    this.dupOf,
    this.refundOf,
    this.creditKind,
    this.sms,
    this.sugg = const [],
    this.tags = const {},
    this.splits = const [],
  });

  final int id, paise;

  // source: sms, cash or other (another account, typed in).
  final String name, vpa, acct, sender, ref, note, source;
  final DateTime when;
  final Cat? cat;
  final TxnStatus status;
  final bool inflow, own, reimb, newPayee;
  final int? merchantId, accountId, dupOf, refundOf;

  /// refund, moneyBack or income, once a credit is explained.
  final String? creditKind;

  /// The bank SMS with [brackets] round the facts read from it; null once purged.
  final String? sms;
  final List<Sugg> sugg;
  final Set<String> tags;

  /// (category, paise) shares, biggest first, when one payment covers
  /// several categories; empty otherwise. [cat] is the biggest share.
  final List<(Cat, int)> splits;

  /// "Groceries", or "Groceries +1" for a split payment (capture notifications).
  String get catLabel => cat == null ? '' : (splits.length < 2 ? cat!.full : '${cat!.short} +${splits.length - 1}');

  /// Typed in, not read from an SMS.
  bool get manual => source != 'sms';

  /// The bank SMS; [brackets] mark the facts the parser pulled out. Rebuilt
  /// from the facts once the raw SMS is past its 30 days.
  String get raw {
    final (r, p) = money(paise);
    return sms ??
        'Rs.[${r.replaceAll(',', '')}$p] ${inflow ? 'credited to' : 'debited from'}'
            '${acct.isEmpty ? '' : ' A/c [${acct.split(' ').last}]'} on [${smsDate(when)}]'
            '${vpa.isEmpty ? '' : ' ${inflow ? 'from' : 'to'} VPA [$vpa]'}.'
            '${ref.isEmpty ? '' : ' UPI Ref [$ref].'}';
  }
}
