// The transaction model. Rows come from the ledger repositories.
import 'package:tracker/data/models/category.dart';
import 'package:tracker/utils/format.dart';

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

  /// What a summary counts as spend: waiting for a category or filed, and not reimbursable.
  bool get isSpend => (status == TxnStatus.needs || status == TxnStatus.filed) && !reimb;

  /// Waiting on you: a spend without a category, a possible duplicate, an unreadable SMS.
  bool get waits => status == TxnStatus.needs || status == TxnStatus.dup || status == TxnStatus.unread;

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

/// What's stored, for the privacy page.
typedef StoredCounts = ({int txns, int sms, int payees});
