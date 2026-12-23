import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/services/platform_service.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/data/services/sms_parser.dart';
import 'package:tracker/config/dependencies.dart';

void main() {
  final now = DateTime(2026, 11, 8, 14);
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('hisaab'));
  tearDown(() => dir.deleteSync(recursive: true));

  Ledger onboarded() {
    final inbox = sampleInbox(now);
    return Ledger.memory(clock: () => now)
      ..capture.finishOnboarding(sms: true, since: DateTime(2026, 11), found: scanInbox(inbox), inbox: inbox);
  }

  test('a backup imports into a fresh install, filing and all', () async {
    final a = onboarded(), t = a.transactions.queue().first;
    a.transactions.file(t.id, cats.first);
    a.backup.backupTo('${dir.path}/backup.db');

    final b = Ledger.open('${dir.path}/live.db'); // a file in WAL mode, as on the phone
    expect(b.settings.onboarded, isFalse);
    await b.backup.restoreFrom('${dir.path}/backup.db');
    expect(b.settings.onboarded, isTrue);
    expect(b.transactions.counts, a.transactions.counts);
    expect((b.transactions.txn(t.id)!.status, b.transactions.txn(t.id)!.cat), (TxnStatus.filed, cats.first));
    b.dispose();
  });

  test("a file that isn't a backup changes nothing", () async {
    final s = onboarded(), before = s.transactions.counts;
    File('${dir.path}/notes.db').writeAsStringSync('not a database');
    await expectLater(s.backup.restoreFrom('${dir.path}/notes.db'), throwsFormatException);
    expect(s.transactions.counts, before);
  });
}
