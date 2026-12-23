// A demo ledger for presentations: four months of a believable Bengaluru
// spender, fed through the real capture path (bank SMS -> Ledger.ingest) and
// filed the way a user would, then saved as a Hisaab backup file.
//
//   flutter test tool/demo_db.dart     ->  build/hisaab-demo.db
//
// Load it from Settings -> Import backup. That REPLACES the phone's ledger:
// back up first, or use an emulator / spare phone.
// Dates are relative to today, so regenerate right before a demo.
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/sms.dart';
import 'package:tracker/data/models/summary.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/utils/format.dart';
import 'package:tracker/data/services/sms_parser.dart';
import 'package:tracker/config/dependencies.dart';

const out = 'build/hisaab-demo.db';

/// What the user did with a payment once it was captured.
class Did {
  Did(this.cat, {this.rule = true, this.note = '', this.tags = const {}, this.reimb = false, this.split, this.credit});
  final Cat? cat;
  final bool rule, reimb;
  final String note;
  final Set<String> tags;
  final List<(Cat, int)>? split;

  /// income, moneyBack or refund, for money in.
  final String? credit;
}

void main() {
  test('build the demo ledger', () async {
    final now = DateTime.now(), r = Random(7);
    final start = DateTime(now.year, now.month - 4, 1);
    final recent = now.subtract(const Duration(hours: 36)); // after this: captured live, auto-filed
    final inbox = <Sms>[], live = <Sms>[], did = <String, Did>{};
    final cash = <({DateTime at, int paise, Cat cat, String payee, String note})>[];
    var refNo = 633000000000;

    String rs(int p) => (p / 100).toStringAsFixed(2);
    String mon(DateTime t) => '${dayMon(t).replaceAll(' ', '-')}-${t.year % 100}';
    int amt(int lo, int hi, {bool paise = false}) => (lo + r.nextInt(hi - lo + 1)) * 100 + (paise ? r.nextInt(100) : 0);
    DateTime at(DateTime day, int h0, int h1) => DateTime(day.year, day.month, day.day, h0 + r.nextInt(h1 - h0), r.nextInt(60));

    // One SMS; [d] is what the user later does with it.
    String sms(DateTime t, String sender, String Function(String ref) body, [Did? d]) {
      final ref = '${++refNo}';
      if (t.isAfter(now)) return ref;
      (t.isAfter(recent) ? live : inbox).add((sender: sender, body: body(ref), at: t));
      if (d != null) did[ref] = d;
      return ref;
    }

    String upi(DateTime t, int p, String vpa, Did d, {bool inflow = false}) => sms(
        t,
        'VM-HDFCBK',
        (ref) => 'Rs.${rs(p)} ${inflow ? 'credited to' : 'debited from'} A/c XX1111 on ${smsDate(t)} '
            '${inflow ? 'from' : 'to'} VPA $vpa. UPI Ref $ref.',
        d);
    String sent(DateTime t, int p, String name, Did d) => sms(
        t,
        'VM-HDFCBK',
        (ref) => 'Sent Rs.${rs(p)}\nFrom HDFC Bank A/C *1111\nTo $name\nOn ${smsDate(t).replaceAll('-', '/')}\n'
            'Ref $ref\nNot You?\nCall 18002586161/SMS BLOCK UPI to 7308080808',
        d);
    String icici(DateTime t, int p, String name, Did d) => sms(
        t,
        'VK-ICICIB',
        (ref) => 'ICICI Bank Acct XX2222 debited for Rs ${rs(p)} on ${mon(t)}; $name credited. UPI:$ref. '
            'Call 18002662 for dispute.',
        d);
    void manual(DateTime t, int p, Cat c, String payee, [String note = '']) {
      if (!t.isAfter(now)) cash.add((at: t, paise: p, cat: c, payee: payee, note: note));
    }

    // ---- Four months, day by day ------------------------------------------
    final tripStart = DateTime(now.year, now.month, now.day - 45);
    final trip = [for (var i = 0; i < 4; i++) DateTime(tripStart.year, tripStart.month, tripStart.day + i)];
    bool onTrip(DateTime d) => trip.any((t) => t.year == d.year && t.month == d.month && t.day == d.day);

    for (var day = start; !day.isAfter(now); day = DateTime(day.year, day.month, day.day + 1)) {
      final weekday = day.weekday <= 5, dom = day.day;

      // Monthly: salary, savings transfer, rent, society, bills, subscriptions.
      if (dom == 1) {
        sms(at(day, 9, 11), 'VM-HDFCBK',
            (ref) => 'Rs.${rs(16480000)} credited to A/c XX1111 on ${smsDate(day)} by NEFT from NORTHWIND LABS PVT LTD. Ref $ref.',
            Did(null, credit: 'income'));
      }
      if (dom == 2) {
        final t = at(day, 10, 12), p = 2500000;
        final ref = sms(t, 'VM-HDFCBK',
            (ref) => 'Rs.${rs(p)} debited from A/c XX1111 on ${smsDate(t)} to A/c XX2222. IMPS Ref $ref.');
        final t2 = t.add(const Duration(minutes: 1));
        if (!t2.isAfter(now)) {
          (t2.isAfter(recent) ? live : inbox).add((
            sender: 'VK-ICICIB',
            body: 'Dear Customer, Acct XX2222 is credited with Rs ${rs(p)} on ${mon(t)} from A/c XX1111. IMPS Ref $ref.',
            at: t2,
          ));
        }
      }
      if (dom == 3) upi(at(day, 9, 12), 3200000, 'suresh.rao@okicici', Did(home, note: 'Flat rent'));
      if (dom == 5) manual(at(day, 10, 12), 450000, home, 'Lakshmi', 'Cook & cleaning, monthly');
      if (dom == 8) sent(at(day, 18, 21), 350000, 'GREENWOOD RESIDENCY ASSN', Did(home, note: 'Maintenance'));
      if (dom == 10) sent(at(day, 19, 22), 117800, 'ACT FIBERNET', Did(bills));
      if (dom == 12) upi(at(day, 11, 14), 59900, 'airtel.postpaid@icici', Did(bills));
      if (dom == 15) upi(at(day, 12, 18), amt(1350, 2350), 'bescom.billdesk@hdfcbank', Did(bills, note: 'Electricity'));
      if (dom == 18) upi(at(day, 7, 9), 64900, 'netflix@hdfcbank', Did(fun));
      if (dom == 22) upi(at(day, 7, 9), 11900, 'spotify.india@icici', Did(fun));
      if (dom == 6) upi(at(day, 6, 8), 199900, 'ironhouse.gym@okaxis', Did(health, note: 'Membership'));

      if (onTrip(day)) {
        // The Goa trip: everything tagged, paid on the go.
        final tags = {'goa-trip'};
        upi(at(day, 12, 15), amt(450, 1400), 'q771203456@ybl', Did(food, rule: false, tags: tags));
        upi(at(day, 19, 23), amt(1200, 3200), 'q771209981@ybl', Did(food, rule: false, tags: tags, note: 'Beach shack dinner'));
        manual(at(day, 10, 18), amt(600, 1800), travel, 'Goa taxi', 'Cash');
        if (day == trip[1]) upi(at(day, 16, 18), 240000, 'q771205522@ybl', Did(fun, rule: false, tags: tags, note: 'Scuba dive'));
        continue;
      }
      if (day == DateTime(tripStart.year, tripStart.month, tripStart.day - 20)) {
        upi(at(day, 21, 23), 984200, 'indigo.airlines@icici', Did(travel, tags: {'goa-trip'}, note: 'BLR-GOI return'));
        upi(at(day, 22, 23), 745000, 'makemytrip@icici', Did(travel, tags: {'goa-trip'}, note: 'Hotel, 3 nights'));
      }

      // Food.
      if (r.nextDouble() < .6) upi(at(day, 9, 18), amt(60, 180), 'chaipoint@axisbank', Did(food));
      if (r.nextDouble() < .35) sent(at(day, 7, 11), amt(20, 45), 'RAMESH TEA STALL', Did(food));
      if (weekday && r.nextDouble() < .7) upi(at(day, 12, 14), amt(120, 260), 'q482910733@ybl', Did(food));
      if (r.nextDouble() < .4) upi(at(day, 19, 23), amt(180, 650), 'swiggy@icici', Did(food));
      if (r.nextDouble() < .2) upi(at(day, 19, 23), amt(220, 720), 'zomato@ptybl', Did(food));
      if (!weekday && r.nextDouble() < .5) {
        upi(at(day, 20, 22), amt(1800, 3600), 'asha.k@okhdfcbank', Did(food, rule: false, note: 'Dinner, split with Asha'));
      }

      // Groceries.
      if (r.nextDouble() < .25) upi(at(day, 8, 22), amt(150, 900, paise: true), 'blinkit@hdfcbank', Did(groc));
      if (r.nextDouble() < .15) upi(at(day, 8, 22), amt(99, 600, paise: true), 'zepto@ybl', Did(groc));
      if (day.weekday == DateTime.sunday) icici(at(day, 10, 13), amt(1100, 2600, paise: true), 'BIGBASKET', Did(groc));
      if (day.weekday == DateTime.saturday) manual(at(day, 8, 10), amt(150, 400), groc, 'Vegetable vendor');
      if (dom == 14 || dom == 28) {
        final p = amt(2400, 4200, paise: true), h = (p * .22).round();
        sent(at(day, 17, 20), p, 'DMART', Did(groc, split: [(groc, p - h), (home, h)], note: 'Monthly stock-up + cleaning'));
      }

      // Transport.
      if (weekday && r.nextDouble() < .35) {
        final work = r.nextDouble() < .3;
        sent(at(day, 8, 20), amt(180, 420), 'UBER INDIA',
            Did(trans, tags: work ? {'work'} : const {}, reimb: work, note: work ? 'Client visit' : ''));
      }
      if (r.nextDouble() < .2) upi(at(day, 8, 21), amt(60, 140), 'rapido.bike@ybl', Did(trans));
      if (dom % 10 == 4) upi(at(day, 8, 9), 50000, 'bmrcl.recharge@hdfcbank', Did(trans, note: 'Metro card'));
      if (dom == 9 || dom == 24) sent(at(day, 18, 21), amt(1800, 2600, paise: true), 'CITY FUELS', Did(trans, note: 'Petrol'));
      if (r.nextDouble() < .12) manual(at(day, 9, 21), amt(80, 220), trans, 'Auto');

      // Shopping.
      if (r.nextDouble() < .16) upi(at(day, 10, 23), amt(299, 3499), 'amazon@apl', Did(shop));
      if (r.nextDouble() < .06) upi(at(day, 10, 23), amt(499, 4999), 'flipkart@axisbank', Did(shop));
      if (dom == 20) upi(at(day, 13, 22), amt(899, 2499), 'myntra@icici', Did(shop));
      if (r.nextDouble() < .04) upi(at(day, 13, 22), amt(450, 1800), 'nykaa@ybl', Did(shop));

      // Health, fun, learning, people.
      if (r.nextDouble() < .05) upi(at(day, 10, 21), amt(240, 1200, paise: true), 'apollopharmacy@icici', Did(health));
      if (r.nextDouble() < .05) upi(at(day, 11, 22), amt(350, 900), 'bookmyshow@icici', Did(fun));
    }

    // One-offs.
    DateTime ago(int days, int h) => DateTime(now.year, now.month, now.day - days, h, r.nextInt(60));
    sent(ago(70, 18), 80000, 'DR MEHTA CLINIC', Did(health, note: 'Consultation'));
    upi(ago(60, 22), 49900, 'udemy@icici', Did(edu, note: 'Flutter course'));
    upi(ago(25, 21), 299900, 'coursera@icici', Did(edu));
    upi(ago(33, 19), 250000, 'rohan.m@ybl', Did(other, rule: false, tags: {'birthday'}, note: "Rohan's birthday gift"));
    final shoes = ago(19, 21), p = 329900;
    upi(shoes, p, 'amazon@apl', Did(shop, split: [(shop, 279900), (edu, 50000)], note: 'Running shoes + a book'));
    upi(ago(11, 15), p, 'amazon@apl', Did(null, credit: 'refund'), inflow: true);
    upi(ago(9, 11), 120000, 'asha.k@okhdfcbank', Did(null, credit: 'moneyBack'), inflow: true);
    upi(ago(40, 14), 180000, 'asha.k@okhdfcbank', Did(null, credit: 'moneyBack'), inflow: true);

    // The last day and a half: what the queue shows on stage.
    DateTime h(int hoursAgo) => now.subtract(Duration(hours: hoursAgo, minutes: r.nextInt(50)));
    upi(h(30), 41200, 'swiggy@icici', Did(food));
    sent(h(26), amt(180, 420), 'UBER INDIA', Did(trans));
    upi(h(22), 54700, 'blinkit@hdfcbank', Did(groc));
    sent(h(20), 34000, 'BLUE TOKAI COFFEE', Did(null)); // new payee: waits for a category
    final z = h(6);
    final zref = upi(z, 29900, 'zomato@ptybl', Did(food));
    if (!z.isAfter(now)) {
      live.add((
        sender: 'AX-AMZPAY',
        body: 'Paid Rs.299.00 to Zomato using Amazon Pay UPI from HDFC Bank XX1111. Ref $zref.',
        at: z.add(const Duration(minutes: 1)),
      )); // the wallet echo: a possible duplicate
    }
    final imps = h(4);
    sms(imps, 'VM-HDFCBK',
        (ref) => 'Your a/c no. XXXXXXXX1111 is debited for Rs.2150.00 on ${smsDate(imps)} '
            'and a/c linked to mobile 9XXXXXX000 credited (IMPS Ref no $ref).'); // unreadable: payee not found
    upi(h(3), 389900, 'decathlon.india@icici', Did(null)); // new payee
    upi(h(2), 75000, 'rohan.m@ybl', Did(null), inflow: true); // money in, not explained yet

    // ---- Feed it through the app's own rules -------------------------------
    final dir = Directory.systemTemp.createTempSync('hisaab-demo');
    final s = Ledger.open('${dir.path}/demo.db');
    s.capture.finishOnboarding(sms: true, since: start, found: scanInbox([...inbox, ...live]), inbox: inbox);

    int? idOf(String ref) =>
        s.db.select("SELECT id FROM txns WHERE ref = ? AND status <> 'dup' ORDER BY id", [ref]).firstOrNull?['id'] as int?;

    // Oldest first, as a user clears the queue. Safe to repeat: each step is
    // a no-op the second time.
    void apply() {
      final rows = [
        for (final MapEntry(key: ref, value: d) in did.entries)
          if (idOf(ref) case final id?) (id, d),
      ]..sort((a, b) => a.$1 - b.$1);
      for (final (id, d) in rows) {
        final t = s.transactions.txn(id)!;
        if (t.status == TxnStatus.needs && d.cat != null) s.transactions.file(id, d.cat!, remember: d.rule);
        if (d.split != null) s.transactions.split(id, d.split!);
        if (d.note.isNotEmpty || d.tags.isNotEmpty || d.reimb) s.transactions.saveDetails(id, note: d.note, tags: d.tags, reimb: d.reimb);
        if (d.credit == 'refund') {
          if (s.transactions.refundMatch(t) case final paid?) s.transactions.linkRefund(id, paid.id);
        } else if (d.credit != null) {
          s.transactions.explainCredit(id, d.credit!);
        }
      }
    }

    apply();
    for (final c in cash) {
      final id = s.transactions.addManual(paise: c.paise, cats: [c.cat], at: c.at, payee: c.payee, note: c.note);
      if (onTrip(c.at)) s.transactions.saveDetails(id, tags: {'goa-trip'});
    }

    // Tidy-ups a user would have made.
    for (final (vpa, name) in [
      ('q482910733@ybl', 'Udupi Grand'),
      ('q771203456@ybl', 'Anjuna Café'),
      ('q771209981@ybl', 'Sunset Shack'),
      ('q771205522@ybl', 'Coral Dive Centre'),
      ('bmrcl.recharge@hdfcbank', 'Namma Metro'),
    ]) {
      final id = s.db.select('SELECT id FROM txns WHERE vpa = ? LIMIT 1', [vpa]).firstOrNull?['id'] as int?;
      if (id != null) s.transactions.rename(id, name);
    }
    for (final a in s.accounts.all) {
      s.accounts.setAlias(a.id, a.bank == 'HDFC' ? 'Salary' : 'Savings');
    }

    // Live capture from here on: known payees file themselves.
    s.settings.autoFile = true;
    s.capture.fileInbox(live);
    apply();

    s.settings.purgeRaw(); // raw SMS older than 30 days go, as on a phone
    final f = File(out)..parent.createSync(recursive: true);
    if (f.existsSync()) f.deleteSync(); // VACUUM INTO won't overwrite
    s.backup.backupTo(out);

    final c = s.transactions.counts, q = s.transactions.queue();
    final month = Summary(s.transactions.between(DateTime(now.year, now.month), now), s.transactions.txn);
    // ignore: avoid_print
    print('Wrote $out: ${c.txns} payments, ${c.payees} payees, ${s.categories.ruleCount} rules, ${q.length} in queue '
        '(${q.map((t) => t.status.name).join(', ')}). This month: ${rupees(month.spent)} spent.');
    expect(q.map((t) => t.status).toSet(), containsAll([TxnStatus.needs, TxnStatus.dup, TxnStatus.unread]));
    final fresh = Ledger.open('${dir.path}/fresh.db'); // the Import backup path
    await fresh.backup.restoreFrom(out);
    expect(fresh.transactions.counts, c);
    fresh.dispose();
    s.dispose();
    dir.deleteSync(recursive: true);
  });
}
