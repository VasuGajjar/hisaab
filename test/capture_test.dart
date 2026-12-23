// The capture notification's buttons, against a fake Android side.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/services/platform_service.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/data/services/sms_parser.dart';
import 'package:tracker/config/dependencies.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 11, 8, 14);
  final posted = <Map<Object?, Object?>>[];

  setUp(() {
    posted.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('hisaab/capture'), (call) async {
      if (call.method == 'notifyCapture') posted.add(call.arguments as Map<Object?, Object?>);
      return null;
    });
  });

  Ledger imported() {
    final inbox = sampleInbox(now);
    return Ledger.memory(clock: () => now)
      ..capture.finishOnboarding(sms: true, since: DateTime(2026, 11), found: scanInbox(inbox), inbox: inbox);
  }

  int idOf(Ledger s, String name) => s.transactions.queue().firstWhere((t) => t.name == name).id;

  test('a category button files, then offers Undo for 8 s; Undo asks again', () async {
    final s = imported();
    final chai = idOf(s, 'Chai Point');
    await s.capture.notificationAction({'id': chai, 'cat': 'food'});
    expect((s.transactions.txn(chai)!.status, s.transactions.txn(chai)!.cat, s.categories.ruleOf(chai)), (TxnStatus.filed, food, 'food'));
    expect((posted.last['title'], posted.last['timeout']), ('Filed · Chai Point as Food & dining', 8000));

    final undo = (posted.last['actions'] as List).single as Map;
    await s.capture.notificationAction({'id': chai, ...undo.cast<String, Object?>()});
    expect((s.transactions.txn(chai)!.status, s.categories.ruleOf(chai)), (TxnStatus.needs, null)); // rule as it was before
    expect(posted.last['title'], '₹180.00 paid to Chai Point'); // the prompt again
  });

  test('Not an expense takes the notification down', () async {
    final s = imported();
    final id = idOf(s, 'PhonePe merchant ••0113');
    await s.capture.notificationAction({'id': id, 'ignore': true});
    expect(s.transactions.txn(id)!.status, TxnStatus.ignored);
    expect(posted.last, {'id': id, 'cancel': true});
  });

  test('a stale button (already filed in the app) does nothing', () async {
    final s = imported();
    final id = idOf(s, 'Chai Point');
    s.transactions.file(id, groc);
    await s.capture.notificationAction({'id': id, 'cat': 'food'});
    expect(s.transactions.txn(id)!.cat, groc);
    expect(posted, isEmpty);
  });
}
