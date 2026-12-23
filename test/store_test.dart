import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/summary.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/utils/format.dart';
import 'package:tracker/data/services/platform_service.dart';
import 'package:tracker/data/services/sms_parser.dart';
import 'package:tracker/config/dependencies.dart';
import 'package:tracker/data/services/ledger_database.dart';

final now = DateTime(2026, 11, 8, 14);

/// The sample inbox imported from 1 Nov, as onboarding does it.
Ledger imported({Set<String> off = const {}}) {
  final inbox = sampleInbox(now);
  return Ledger.memory(clock: () => now)
    ..capture.finishOnboarding(sms: true, since: DateTime(2026, 11), found: scanInbox(inbox), off: off, inbox: inbox);
}

Summary stats(Ledger s, DateTime from, DateTime to) => Summary(s.transactions.between(from, to), s.transactions.txn);

Txn by(Ledger s, String name, {TxnStatus? status}) =>
    s.transactions.between(DateTime(2026), DateTime(2027)).firstWhere((t) => t.name == name && (status == null || t.status == status));

void main() {
  test('import: statuses, payees, skipped SMS', () {
    final s = imported();
    final all = s.transactions.between(DateTime(2026, 11), DateTime(2026, 12));
    expect(all.length, 15); // 17 SMS minus the OTP and the personal one
    expect(s.accounts.labels, ['HDFC ••1111', 'ICICI ••2222']);
    expect(s.transactions.queue().length, 11);
    expect(s.transactions.queue().map((t) => t.status).toSet().length, 3);

    expect(by(s, 'Swiggy').status, TxnStatus.needs);
    expect(by(s, 'Asha K').status, TxnStatus.credit);
    expect(by(s, 'BigBasket').acct, 'ICICI ••2222');
    expect(by(s, 'Uber India').ref, '631200000006');
    expect(by(s, 'Payee not found').status, TxnStatus.unread);
    expect(by(s, 'To ICICI ••2222').status, TxnStatus.ignored);
    expect(by(s, 'From HDFC ••1111').status, TxnStatus.ignored);

    final chai = by(s, 'Chai Point');
    expect((chai.newPayee, chai.sugg.first.cat, chai.sugg.first.why), (true, food, 'guess'));
    expect(chai.raw, contains('[chaipoint@axisbank]'));
  });

  test('the same SMS twice is read once; unknown senders never', () {
    final s = imported();
    const body = 'Rs.450.00 debited from A/c XX1111 on 08-11-26 to VPA swiggy@icici. UPI Ref 631200000008.';
    expect(s.capture.ingest('VM-HDFCBK', body, DateTime(2026, 11, 8, 13, 42)), isNull);
    expect(s.capture.ingest('BX-RANDOM', body.replaceAll('450', '451'), now), isNull);
  });

  test('switched-off banks and wallets are dropped', () {
    final s = imported(off: {'ICICI', 'Amazon Pay'});
    expect(s.accounts.bankList.where((b) => !b.on).map((b) => b.bank.name), ['ICICI', 'Amazon Pay']);
    expect(s.accounts.labels, ['HDFC ••1111', 'ICICI ••2222']); // kept: a transfer to it is still yours
    expect(s.transactions.between(DateTime(2026, 11), DateTime(2026, 12)).where((t) => t.acct.startsWith('ICICI')), isEmpty);
    expect(s.transactions.queue().where((t) => t.status == TxnStatus.dup), isEmpty);
  });

  test('remember files the payee\'s waiting payments; the next is 1 tap, or 0 with auto-file', () {
    final s = imported();
    List<Txn> waiting() => s.transactions.queue().where((t) => t.name == 'Swiggy').toList();
    final swiggy = waiting();
    expect(swiggy.length, 3);
    expect(s.transactions.file(swiggy[0].id, food, remember: false), 0);
    expect((waiting().length, s.categories.ruleCount), (2, 0));
    expect(s.transactions.file(swiggy[1].id, food), 1); // and the last one waiting
    expect(waiting(), isEmpty);
    expect((s.categories.ruleCount, s.categories.rulesList.single.cat), (1, food));

    String sms(int rs, String ref) => 'Rs.$rs.00 debited from A/c XX1111 on 08-11-26 to VPA swiggy@icici. UPI Ref $ref.';
    final next = s.transactions.txn(s.capture.ingest('VM-HDFCBK', sms(300, '631200000010'), now)!)!;
    expect((next.status, next.newPayee, next.sugg.first.cat, next.sugg.first.why), (TxnStatus.needs, false, food, '3×'));
    s.settings.autoFile = true;
    final auto = s.transactions.txn(s.capture.ingest('VM-HDFCBK', sms(301, '631200000011'), now.add(const Duration(hours: 1)))!)!;
    expect((auto.status, auto.cat), (TxnStatus.filed, food));
  });

  test('duplicate: merge keeps the bank SMS; undo brings it back', () {
    final s = imported();
    final dup = s.transactions.queue().singleWhere((t) => t.status == TxnStatus.dup);
    final bank = s.transactions.txn(dup.dupOf!)!;
    expect((dup.sender, bank.sender, bank.status), ('AX-AMZPAY', 'VM-HDFCBK', TxnStatus.needs));
    expect(stats(s, DateTime(2026, 11), DateTime(2026, 12)).payments, 9); // the echo isn't counted

    final undo = s.transactions.undoPoint(dup.id);
    s.transactions.mergeDup(dup.id);
    expect(s.transactions.txn(dup.id), isNull);
    undo();
    expect(s.transactions.txn(dup.id)!.status, TxnStatus.dup);

    s.transactions.keepBoth(dup.id);
    expect(s.transactions.txn(dup.id)!.status, TxnStatus.needs);
    expect(stats(s, DateTime(2026, 11), DateTime(2026, 12)).payments, 10);
  });

  test('refund: matched to the order, netted from its category', () {
    final s = imported();
    final order = s.transactions.queue().singleWhere((t) => t.name == 'Myntra');
    s.transactions.file(order.id, shop);
    final refund = by(s, 'Myntra', status: TxnStatus.credit);
    expect(s.transactions.refundMatch(refund)!.id, order.id);

    final before = stats(s, DateTime(2026, 11), DateTime(2026, 12));
    expect(before.byCat.any((c) => c.cat == shop), isTrue);
    s.transactions.linkRefund(refund.id, order.id);
    final after = stats(s, DateTime(2026, 11), DateTime(2026, 12));
    expect(after.byCat.any((c) => c.cat == shop), isFalse);
    expect(before.spent - after.spent, 149900);
    expect((after.refunds, after.inflow, after.own), (149900, 120000, 500000));
    expect(s.transactions.refundMatch(s.transactions.txn(refund.id)!), isNull);
  });

  test('stats: spend, payments, categories, months', () {
    final s = imported();
    final m = DateTime(2026, 11), end = DateTime(2026, 12);
    // 9 spends: 1499 + 386 + 412 + 60 + 299 + 1326.40 + 212 + 180 + 450.
    expect(stats(s, m, end).spent, 482440);
    expect(stats(s, m, end).unc?.paise, 482440);
    s.transactions.file(by(s, 'BigBasket').id, groc);
    s.transactions.addManual(paise: 24000, cats: [food], at: DateTime(2026, 11, 8, 13, 15), note: 'Lunch, office canteen');
    final st = stats(s, m, end);
    expect((st.spent, st.payments, st.byCat.first.cat, st.byCat.first.paise), (506440, 10, groc, 132640));

    // Reimbursable spends are kept out.
    s.transactions.file(by(s, 'BigBasket').id, groc, reimb: true);
    expect(stats(s, m, end).spent, 506440 - 132640);
  });

  test('unreadable SMS: fill in the gaps, or delete it', () {
    final s = imported();
    final imps = s.transactions.queue().last;
    expect((imps.status, imps.paise, imps.acct), (TxnStatus.unread, 215000, 'HDFC ••1111'));
    final undo = s.transactions.undoPoint(imps.id);
    s.transactions.fillUnread(imps.id, out: true, name: 'Landlord', cats: [home]);
    expect((s.transactions.txn(imps.id)!.status, s.transactions.txn(imps.id)!.cat, s.transactions.txn(imps.id)!.name), (TxnStatus.filed, home, 'Landlord'));
    undo();
    s.transactions.deleteTxn(imps.id);
    expect(s.transactions.txn(imps.id), isNull);
    expect(s.db.select('SELECT COUNT(*) n FROM sms WHERE body LIKE ?', ['%IMPS Ref no%']).first['n'], 0);
  });

  test('learn a format: the ones like it are filled, the next is read by itself; undo forgets it', () {
    final s = imported();
    int nach(String rs, int day, int h) => s.capture.ingest('JX-CBSSBI-S',
        'Dear Customer, Your A/C XXXXX654321 has a debit by NACH of Rs $rs on $day/11/26. Avl Bal Rs 50,123.45. Download YONO - SBI',
        DateTime(2026, 11, day, h))!;
    final a = nach('2,500.00', 6, 9), b = nach('1,000.00', 7, 9);
    expect((s.transactions.txn(a)!.status, s.transactions.txn(b)!.status), (TxnStatus.unread, TxnStatus.unread));

    final undo = s.transactions.undoPoint(a);
    expect(s.transactions.fillUnread(a, out: true, name: 'SIP', cats: [home], learn: true), 1);
    expect((s.transactions.txn(b)!.status, s.transactions.txn(b)!.name, s.transactions.txn(b)!.cat), (TxnStatus.filed, 'SIP', home));
    expect(by(s, 'Payee not found').status, TxnStatus.unread); // the HDFC IMPS is another format

    final c = s.transactions.txn(nach('300.00', 8, 9))!;
    expect((c.status, c.name, c.inflow, c.sugg.first.cat), (TxnStatus.needs, 'SIP', false, home));

    undo();
    expect((s.transactions.txn(a)!.status, s.transactions.txn(b)!.status, s.transactions.txn(b)!.name), (TxnStatus.unread, TxnStatus.unread, 'Payee not found'));
    expect(s.transactions.txn(nach('400.00', 8, 10))!.status, TxnStatus.unread);
  });

  test('raw SMS go after 30 days, unreadable ones stay', () {
    final s = imported();
    final later = Ledger(s.db, clock: () => now.add(const Duration(days: 40)));
    expect(later.db.select('SELECT COUNT(*) n FROM sms').first['n'], 1);
    expect(by(later, 'Swiggy').raw, contains('[swiggy@icici]')); // rebuilt from the facts
  });

  test('tags, notes, rename', () {
    final s = imported();
    final t = by(s, 'Chai Point');
    s.transactions.file(t.id, food, note: 'team chai', tags: {'office', 'team'});
    s.transactions.rename(t.id, 'Chai Point, office');
    final f = s.transactions.txn(t.id)!;
    expect((f.note, f.name), ('team chai', 'Chai Point, office'));
    expect(f.tags, {'office', 'team'});
    expect(s.transactions.tagsInUse.toSet(), {'office', 'team'});
  });

  test('sms off: nothing imported, nothing captured; turning it on catches up', () {
    final s = Ledger.memory(clock: () => now)..capture.finishOnboarding(sms: false, since: DateTime(2026, 11));
    expect((s.settings.onboarded, s.settings.smsOn, s.transactions.isEmpty, s.settings.captureOn), (true, false, true, false));
    s.capture.turnOnSms(sampleInbox(now));
    expect((s.settings.smsOn, s.settings.captureOn, s.transactions.queue().length), (true, true, 11));
    s.settings.smsOff();
    expect(s.settings.captureOn, false);
  });

  test('inbox re-reads overlap safely; the cursor moves on', () {
    final s = imported();
    expect(s.capture.inboxFrom, DateTime(2026, 11, 8, 13, 32)); // newest SMS 1:42 pm, less 10 min
    final before = s.transactions.between(DateTime(2026), DateTime(2027)).length;
    s.capture.fileInbox(sampleInbox(now));
    expect(s.transactions.between(DateTime(2026), DateTime(2027)).length, before);

    // The receiver and the inbox stamp one SMS a moment apart: still one row.
    const body = 'Rs.450.00 debited from A/c XX1111 on 08-11-26 to VPA swiggy@icici. UPI Ref 631200000008.';
    expect(s.capture.ingest('VM-HDFCBK', body, DateTime(2026, 11, 8, 13, 42, 3)), isNull);

    final later = DateTime(2026, 11, 8, 15, 5);
    s.capture.fileInbox([
      (sender: 'VM-HDFCBK', body: 'Rs.99.00 debited from A/c XX1111 on 08-11-26 to VPA zepto@ybl. UPI Ref 631200000016.', at: later),
    ]);
    expect(s.capture.inboxFrom, later.subtract(const Duration(minutes: 10)));
    expect(by(s, 'Zepto').status, TxnStatus.needs);
  });

  test('a deleted SMS stays deleted when the app is reopened; Undo still works', () {
    final s = imported();
    int rows() => s.transactions.between(DateTime(2026), DateTime(2027)).length;
    final before = rows(), newest = by(s, 'Swiggy'); // 1:42 pm: every reopen reads it again
    final undo = s.transactions.undoPoint(newest.id);
    s.transactions.deleteTxn(newest.id);
    expect((rows(), s.transactions.counts.sms), (before - 1, before - 1)); // its text is gone too

    final again = Ledger(s.db, clock: () => now)..capture.fileInbox(sampleInbox(now));
    expect(again.transactions.txn(newest.id), isNull);
    expect(rows(), before - 1);

    undo();
    s.capture.fileInbox(sampleInbox(now));
    expect((rows(), s.transactions.txn(newest.id)!.raw.isNotEmpty), (before, true));
  });

  test('raw SMS not kept: reopening reads nothing twice', () {
    final s = imported()..settings.keepRaw = false;
    final before = s.transactions.between(DateTime(2026), DateTime(2027)).length;
    final again = Ledger(s.db, clock: () => now)..capture.fileInbox(sampleInbox(now));
    expect(again.transactions.between(DateTime(2026), DateTime(2027)).length, before);
  });

  test('upgrades a v1 ledger in place', () {
    final s = imported();
    // Back to v1: undo v2 to v8, and bring back v1's sender allowlist.
    s.db.execute('''
      DROP TABLE splits; DROP TABLE categories; ALTER TABLE merchants DROP COLUMN own;
      DROP TABLE banks; DROP TABLE formats; ALTER TABLE accounts DROP COLUMN alias; DROP TABLE read_sms;
      ALTER TABLE accounts ADD COLUMN tracked INTEGER NOT NULL DEFAULT 1;
      CREATE TABLE senders (code TEXT PRIMARY KEY, bank TEXT NOT NULL, dup_only INTEGER NOT NULL DEFAULT 0,
        enabled INTEGER NOT NULL DEFAULT 1) STRICT;
      INSERT INTO senders (code, bank, enabled) VALUES ('HDFCBK', 'HDFC', 1), ('ICICIB', 'ICICI', 0), ('SARBNK', 'Saraswat', 1);
    ''');
    s.db.userVersion = 1;
    final up = Ledger(s.db, clock: () => now);
    expect((up.db.userVersion, up.transactions.queue().length), (LedgerDatabase.version, 11));
    expect(cats.map((c) => c.key), builtInCats.map((c) => c.key));
    // v4: a switched-off sender's bank stays off; an added one is known by its sender ID.
    final on = {for (final b in up.accounts.bankList) b.bank.name: b.on};
    expect((on['HDFC'], on['ICICI'], on['Saraswat']), (true, false, true));
    expect(up.accounts.banks.last.ids, ['SARBNK']);
  });

  test('v7 drops category icons and keeps the categories', () {
    final s = imported();
    s.categories.saveCat(name: 'Pets', style: travel);
    // Back to v6: categories had an icon name.
    s.db.execute("DROP TABLE read_sms; ALTER TABLE categories ADD COLUMN icon TEXT NOT NULL DEFAULT 'grid'");
    s.db.userVersion = 6;
    final up = Ledger(s.db, clock: () => now);
    expect(up.db.userVersion, LedgerDatabase.version);
    expect([for (final r in up.db.select('PRAGMA table_info(categories)')) r['name']], isNot(contains('icon')));
    expect((cats.length, cats.last.full, up.categories.catStyle(cats.last)), (12, 'Pets', 'travel'));
  });

  test('v8 knows the SMS an older build read, deleted or not from then on', () {
    final s = imported();
    s.db.execute('DROP TABLE read_sms'); // back to v7
    s.db.userVersion = 7;
    final up = Ledger(s.db, clock: () => now), before = up.transactions.counts.txns;
    up.transactions.deleteTxn(by(up, 'Swiggy').id);
    up.capture.fileInbox(sampleInbox(now));
    expect(up.transactions.counts.txns, before - 1);
  });

  test('split: each share counts in its category; one category undoes it', () {
    final s = imported();
    final bb = by(s, 'BigBasket').id;
    s.transactions.split(bb, [(home, 32640), (groc, 100000)]);
    final t = s.transactions.txn(bb)!;
    expect((t.status, t.cat, t.catLabel), (TxnStatus.filed, groc, 'Groceries +1'));
    expect(t.splits, [(groc, 100000), (home, 32640)]);

    final st = stats(s, DateTime(2026, 11), DateTime(2026, 12));
    int inCat(Cat c) => st.byCat.firstWhere((x) => x.cat == c).paise; // the whole payment, in each
    expect((inCat(groc), inCat(home), st.payments, st.spent), (132640, 132640, 9, 482440));
    expect(s.backup.csv(DateTime(2026, 11, 7), DateTime(2026, 11, 8)), contains(',Groceries; Rent & home,'));

    final undo = s.transactions.undoPoint(bb);
    s.transactions.file(bb, groc);
    expect(s.transactions.txn(bb)!.splits, isEmpty);
    undo();
    expect(s.transactions.txn(bb)!.splits.length, 2);

    expect(() => s.transactions.split(bb, [(groc, 100), (home, 100)]), throwsArgumentError); // doesn't add up
    expect(() => s.transactions.split(bb, [(groc, 132640), (home, 0)]), throwsArgumentError);
    s.transactions.saveDetails(bb, note: 'monthly shop');
    expect((s.transactions.txn(bb)!.note, s.transactions.txn(bb)!.splits.length), ('monthly shop', 2));

    // Several categories picked: shared equally, the first takes the odd paisa.
    s.transactions.fileAll(bb, [home, groc, food]);
    expect(s.transactions.txn(bb)!.splits, unorderedEquals([(home, 44214), (groc, 44213), (food, 44213)]));
    expect(s.transactions.txn(bb)!.cat, home);
    s.transactions.fileAll(bb, [groc]);
    expect(s.transactions.txn(bb)!.cat, groc);
    expect(s.transactions.txn(bb)!.splits, isEmpty);
  });

  test('a refund nets every share of a split payment', () {
    final s = imported();
    final order = s.transactions.queue().singleWhere((t) => t.name == 'Myntra');
    s.transactions.split(order.id, [(shop, 99900), (fun, 50000)]);
    s.transactions.linkRefund(by(s, 'Myntra', status: TxnStatus.credit).id, order.id);
    final inStats = stats(s, DateTime(2026, 11), DateTime(2026, 12)).byCat.map((c) => c.cat);
    expect(inStats, isNot(contains(shop)));
    expect(inStats, isNot(contains(fun)));
  });

  test('categories: rename, add, reorder; kept on reopen', () {
    final s = imported();
    s.categories.saveCat(key: 'food', name: 'Eating out', style: food);
    expect((catOf('food')!.full, catOf('food')!.short), ('Eating out', 'Eating out'));
    s.categories.saveCat(name: 'Pets and vet', style: travel);
    final pets = cats.last;
    expect((pets.full, pets.short, pets.light, s.categories.catStyle(pets)), ('Pets and vet', 'Pets', travel.light, 'travel'));
    s.categories.moveCat(pets, 0);
    expect(cats.first, pets);
    s.transactions.file(by(s, 'Chai Point').id, pets);
    expect(by(s, 'Chai Point').cat!.full, 'Pets and vet');
    Ledger(s.db, clock: () => now);
    expect((cats.first.full, cats.length), ('Pets and vet', 12));
  });

  test('delete a category: payments, shares and rules move; Other stays', () {
    final s = imported();
    final chai = by(s, 'Chai Point').id, bb = by(s, 'BigBasket').id, uber = by(s, 'Uber India').id;
    s.transactions.file(chai, food); // also remembers Chai Point → Food
    s.transactions.split(bb, [(groc, 100000), (food, 32640)]); // food merges into groc's share
    s.transactions.split(uber, [(trans, 12000), (food, 9200)]); // food becomes a home share
    expect(s.categories.catUsage(food), (payments: 3, rules: 1));

    s.categories.deleteCat(food, groc);
    expect(cats.map((c) => c.key), isNot(contains('food')));
    expect(s.transactions.txn(chai)!.cat, groc);
    expect(s.transactions.txn(bb)!.cat, groc);
    expect(s.transactions.txn(bb)!.splits, isEmpty); // one share left: plain filing
    expect(s.transactions.txn(uber)!.splits, [(trans, 12000), (groc, 9200)]);
    expect(s.categories.rulesList.single.cat, groc);
    expect(stats(s, DateTime(2026, 11), DateTime(2026, 12)).spent, 482440); // nothing lost

    expect(() => s.categories.deleteCat(catOf('other')!, groc), throwsArgumentError);
    Ledger(s.db, clock: () => now);
    expect(cats.length, 10);
  });

  test('merchant rules: change, forget', () {
    final s = imported();
    s.transactions.file(by(s, 'Chai Point').id, food);
    final r = s.categories.rulesList.single;
    expect((r.name, r.cat, r.count), ('Chai Point', food, 1));
    s.categories.setRule(r.id, groc);
    expect(s.categories.rulesList.single.cat, groc);
    s.categories.setRule(r.id, null);
    expect(s.categories.rulesList, isEmpty);
  });

  test('a payee marked as you: past and new payments are transfers, and back', () {
    final s = imported();
    final m = DateTime(2026, 11), end = DateTime(2026, 12);
    final asha = s.accounts.payees(own: false).firstWhere((p) => p.name == 'Asha K');
    s.accounts.setOwnPayee(asha.id, true);
    // Left as money in: the Myntra refund (not linked to its order here).
    expect((by(s, 'Asha K').status, stats(s, m, end).inflow), (TxnStatus.ignored, 149900));
    const body = 'Rs.500.00 debited from A/c XX1111 on 08-11-26 to VPA asha.k@okhdfcbank. UPI Ref 631200000012.';
    final id = s.capture.ingest('VM-HDFCBK', body, now)!;
    expect((s.transactions.txn(id)!.status, s.transactions.txn(id)!.own), (TxnStatus.ignored, true));
    s.accounts.setOwnPayee(asha.id, false);
    expect((s.transactions.txn(id)!.status, stats(s, m, end).inflow), (TxnStatus.needs, 269900));
  });

  test('banks and accounts: switch off, add', () {
    final s = imported();
    s.accounts.setBankOn('HDFC', false);
    expect(s.accounts.bankList.firstWhere((b) => b.bank.name == 'HDFC').on, false);
    const hdfc = 'Rs.10.00 debited from A/c XX1111 on 08-11-26 to VPA a@ybl. UPI Ref 631200000016.';
    expect(s.capture.ingest('VM-HDFCBK', hdfc, now), isNull);
    s.accounts.setBankOn('HDFC', true);
    expect(s.capture.ingest('VM-HDFCBK', hdfc, now), isNotNull);

    String sms(String rs, String to, String ref) => 'Rs.$rs debited from A/c XX5555 on 08-11-26 to $to. UPI Ref $ref.';
    expect(s.capture.ingest('VM-SARBNK', sms('75.00', 'VPA chai@ybl', '631200000013'), now), isNull); // not a known bank
    s.accounts.addBank('Saraswat', 'Saraswat, SARBNK');
    final added = s.accounts.bankList.last;
    expect((added.bank.name, added.on, added.added, added.accounts.length), ('Saraswat', true, true, 0));
    expect(s.transactions.txn(s.capture.ingest('VM-SARBNK', sms('75.00', 'VPA chai@ybl', '631200000013'), now)!)!.acct, 'Saraswat ••5555');

    s.accounts.addAccount('Paytm Bank', '7788');
    final t = s.capture.ingest('VM-SARBNK', sms('200.00', 'A/c XX7788', '631200000014'), now)!;
    expect((s.transactions.txn(t)!.status, s.transactions.txn(t)!.name), (TxnStatus.ignored, 'To Paytm Bank ••7788'));

    s.accounts.removeBank('Saraswat');
    expect(s.accounts.banks.length, builtInBanks.length);
  });

  test('a phone number added as a bank is read; other numbers never', () {
    final s = imported();
    const body = 'Rs.99.00 debited from A/c XX1111 on 08-11-26 to VPA chai@ybl. UPI Ref 631200000015.';
    expect(s.capture.ingest('+919000011111', body, now), isNull);
    s.accounts.addBank('Test', '9000011111');
    expect(s.capture.ingest('+919000022222', body, now), isNull);
    expect(s.transactions.txn(s.capture.ingest('+919000011111', body, now)!)!.status, TxnStatus.needs);
  });

  test('capture notification wording, by kind of row', () {
    final s = imported();
    Map<String, Object?> n(String name, [TxnStatus? st]) => s.capture.captureNotice(by(s, name, status: st).id)!;
    List<Object?> labels(Map<String, Object?> m) => [for (final a in m['actions'] as List) (a as Map)['label']];

    final chai = n('Chai Point');
    expect((chai['title'], chai['text']), ('₹180.00 paid to Chai Point', 'New payee. What was it for?'));
    expect(labels(chai), ['Add details', 'Not an expense']);

    final swiggy = s.transactions.queue().where((t) => t.name == 'Swiggy').toList();
    s.transactions.file(swiggy[1].id, food, remember: false); // remembering would file swiggy[0] too
    s.transactions.file(swiggy[2].id, food, remember: false);
    final known = s.capture.captureNotice(swiggy[0].id)!;
    expect(known['text'], 'Food & dining 2 times before.');
    expect(labels(known), ['Food & dining', 'Add details']); // 1 tap, no app
    s.transactions.file(swiggy[0].id, food); // the rule auto-file needs

    expect(n('Asha K')['title'], '₹1,200.00 received from Asha K');
    expect(n('Payee not found')['channel'], 'unread');
    expect(s.capture.captureNotice(by(s, 'Zomato', status: TxnStatus.dup).id), isNull);
    expect(s.capture.captureNotice(by(s, 'To ICICI ••2222').id), isNull);

    s.settings.autoFile = true;
    const body = 'Rs.300.00 debited from A/c XX1111 on 08-11-26 to VPA swiggy@icici. UPI Ref 631200000010.';
    final auto = s.capture.captureNotice(s.capture.ingest('VM-HDFCBK', body, now)!)!;
    expect(auto['title'], '₹300.00 to Swiggy · Food & dining');
    expect(labels(auto), ['Undo']);
  });

  test('unfile: back to needs, payee rule as it was', () {
    final s = imported();
    final chai = by(s, 'Chai Point').id;
    s.transactions.file(chai, food);
    expect(s.categories.ruleOf(chai), 'food');
    s.transactions.unfile(chai);
    expect((s.transactions.txn(chai)!.status, s.transactions.txn(chai)!.cat, s.categories.ruleOf(chai)), (TxnStatus.needs, null, null));
  });

  test('CSV: a row per payment, quoted where needed', () {
    final s = imported();
    s.transactions.file(by(s, 'Chai Point').id, food, note: 'team, "chai"', tags: {'office'});
    final lines = s.backup.csv(DateTime(2026, 11, 8), DateTime(2026, 11, 9)).trim().split('\r\n');
    expect(lines.first, startsWith('Date,Time,Payee,Amount,Direction'));
    expect(lines.length, 5); // header + Uber, Asha, Chai Point, Swiggy
    expect(lines[3],
        '2026-11-08,12:10,Chai Point,180.00,out,filed,Food & dining,"team, ""chai""",office,HDFC ••1111,chaipoint@axisbank,631200000009,sms');
  });

  test('check-in wording: pending, then caught up', () {
    final s = imported();
    final c = s.capture.checkIn();
    expect((c.pending, c.title, c.summary), (true, '11 payments need details', 'Oldest from Mon'));
    expect(c.text, 'Swiggy, Chai Point and 6 more · ₹7,273'); // 9 spends + the echo + the IMPS SMS
    expect(c.lines, [
      'Swiggy  ₹450.00',
      'Chai Point  ₹180.00',
      'Uber India  ₹212.00',
      '+6 more to categorise',
      '+2 need a decision: duplicate or unreadable SMS',
    ]);
    for (final t in s.transactions.queue()) {
      t.status == TxnStatus.needs ? s.transactions.file(t.id, food) : s.transactions.deleteTxn(t.id);
    }
    final done = s.capture.checkIn();
    expect((done.pending, done.title), (false, 'All caught up today'));
    expect(done.text, '3 payments filed · ₹842 out. Paid anything in cash or from another account?');
  });

  test('delete all data starts over', () {
    final s = imported();
    s.categories.saveCat(name: 'Pets', style: other);
    s.accounts.addBank('Saraswat', 'SARBNK');
    s.accounts.setBankOn('HDFC', false);
    s.settings.setCurrency(currencyOf('GBP'));
    addTearDown(() => currency = currencies.first);
    s.backup.wipe();
    expect(currency.code, 'INR');
    expect((s.settings.onboarded, s.transactions.isEmpty, cats.length, s.accounts.banks.length, s.accounts.banksOn, s.accounts.all.isEmpty),
        (false, true, 11, builtInBanks.length, builtInBanks.length, true));
    // Starting over reads the same inbox afresh.
    final inbox = sampleInbox(now);
    s.capture.finishOnboarding(sms: true, since: DateTime(2026, 11), found: scanInbox(inbox), inbox: inbox);
    expect(s.transactions.queue().length, 11);
  });}
