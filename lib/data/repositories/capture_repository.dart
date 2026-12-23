// Capture: bank SMS in, payments out. Reads the inbox and the SMS that
// arrive, files each as a payment, and words the notifications about them.
import 'package:flutter/widgets.dart' show AppLifecycleListener, WidgetsBinding;
import 'package:sqlite3/sqlite3.dart';
import 'package:tracker/data/models/category.dart';
import 'package:tracker/data/models/sms.dart';
import 'package:tracker/data/models/summary.dart';
import 'package:tracker/data/models/txn.dart';
import 'package:tracker/data/repositories/account_repository.dart';
import 'package:tracker/data/repositories/category_repository.dart';
import 'package:tracker/data/repositories/repository.dart';
import 'package:tracker/data/repositories/settings_repository.dart';
import 'package:tracker/data/repositories/transaction_repository.dart';
import 'package:tracker/data/services/ledger_database.dart';
import 'package:tracker/data/services/platform_service.dart';
import 'package:tracker/data/services/sms_parser.dart';
import 'package:tracker/utils/format.dart';

/// Two SMS for the same amount this close together may be one payment.
const _dupWindow = Duration(minutes: 10);

class CaptureRepository extends Repository {
  CaptureRepository(
    super.database, {
    required this.platform,
    required this.settings,
    required this.accounts,
    required this.transactions,
    required this.categories,
  });

  final PlatformService platform;
  final SettingsRepository settings;
  final AccountRepository accounts;
  final TransactionRepository transactions;
  final CategoryRepository categories;

  /// Where the next inbox read starts: a little before the newest SMS read
  /// so far, as the inbox isn't always written in order.
  DateTime get inboxFrom => DateTime.fromMillisecondsSinceEpoch(
          int.tryParse(getSetting('seen') ?? '') ?? int.tryParse(getSetting('since') ?? '') ?? 0)
      .subtract(const Duration(minutes: 10));

  /// Onboarding's last step: the banks found (those named in [off] switched
  /// off) and their accounts, then the inbox imported from [since] on.
  void finishOnboarding({
    required bool sms,
    required DateTime since,
    List<Found> found = const [],
    Set<String> off = const {},
    Iterable<Sms> inbox = const [],
  }) {
    tx(() {
      accounts.addFound(found, off);
      putSetting('since', epochMs(since));
      putSetting('sms', sms ? 1 : 0);
      putSetting('onboarded', 1);
      _ingestAll(inbox);
    });
    notify();
  }

  /// SMS access is back: catch up on the inbox since the last read.
  void turnOnSms(Iterable<Sms> inbox) {
    putSetting('sms', 1);
    fileInbox(inbox);
  }

  /// Files whatever in [inbox] is new. Reading overlapping stretches is fine:
  /// an SMS already read is skipped.
  void fileInbox(Iterable<Sms> inbox) {
    tx(() {
      accounts.addFound(scanInbox(inbox, accounts.banks), const {});
      _ingestAll(inbox);
    });
    notify();
  }

  void _ingestAll(Iterable<Sms> inbox) {
    final sorted = [...inbox]..sort((a, b) => a.at.compareTo(b.at));
    for (final s in sorted) {
      _ingest(s.sender, s.body, s.at);
    }
    if (sorted.isNotEmpty && epochMs(sorted.last.at) > (int.tryParse(getSetting('seen') ?? '') ?? 0)) {
      putSetting('seen', epochMs(sorted.last.at));
    }
  }

  /// Reads one SMS. Returns the new transaction's id, or null when it isn't
  /// a payment, names no bank (or one switched off), or was seen before.
  int? ingest(String sender, String body, DateTime at) {
    final id = tx(() => _ingest(sender, body, at));
    if (id != null) notify();
    return id;
  }

  int? _ingest(String header, String body, DateTime at) {
    // A phone number is kept as its last 10 digits, however the carrier wrote it.
    final digits = header.replaceAll(RegExp(r'[\s-]'), '');
    header = RegExp(r'^\+?\d{10,}$').hasMatch(digits) ? digits.substring(digits.length - 10) : header.trim().toUpperCase();
    if (epochMs(at) < (int.tryParse(getSetting('since') ?? '') ?? 0)) return null;
    final b = bankOf(header, body, accounts.banks);
    if (b == null || accounts.banksOff.contains(b.name)) return null;
    final raw = parseSms(body);
    if (raw == null) return null;
    final f = raw.complete ? null : db.select('SELECT * FROM formats WHERE shape = ?', [smsShape(body)]).firstOrNull;
    final p = f == null ? raw : raw.taught(f['inflow'] == 1, f['name'] as String);
    // Read before, even if deleted since: same sender and text within a day.
    // Not an exact time match: the receiver and the inbox can stamp one SMS a
    // moment apart.
    if (db.select('SELECT 1 FROM read_sms WHERE print = ? AND ABS(at - ?) < ?',
        [smsPrint(header, body), epochMs(at), const Duration(days: 1).inMilliseconds]).isNotEmpty) {
      return null;
    }
    final bank = b.name, dupOnly = b.dupOnly;

    Row? acct(String last4) =>
        db.select('SELECT * FROM accounts WHERE last4 = ? ORDER BY bank = ? DESC LIMIT 1', [last4, bank]).firstOrNull;
    var a = p.last4.isEmpty ? null : acct(p.last4);
    if (a == null && p.last4.isNotEmpty && !dupOnly) {
      insert('accounts', {'bank': bank, 'last4': p.last4});
      a = acct(p.last4);
    }

    // A second masked account that is also ours: a transfer, never spend.
    final own = p.inflow == null ? null : p.accts.skip(1).where((l) => l != p.last4).map(acct).nonNulls.firstOrNull;
    if (own == null && !p.complete && dupOnly) return null;

    // Same amount and direction within minutes, and no UPI Ref that says otherwise.
    final twin = p.inflow == null
        ? null
        : db.select(
            "SELECT id FROM txns WHERE source = 'sms' AND paise = ? AND inflow = ? AND ABS(at - ?) <= ? "
            "AND status NOT IN ('dup', 'unread') AND (ref = ? OR ref = '' OR ? = '') ORDER BY ABS(at - ?) LIMIT 1",
            [p.paise, p.inflow! ? 1 : 0, epochMs(at), _dupWindow.inMilliseconds, p.ref, p.ref, epochMs(at)],
          ).firstOrNull;
    // ponytail: a wallet SMS that beats the bank's is dropped, not held for
    // matching; the bank SMS is the source either way.
    if (twin == null && dupOnly) return null;

    database.markRead(header, body, epochMs(at));
    final row = <String, Object?>{
      'paise': p.paise,
      'at': epochMs(at),
      'inflow': p.inflow == true ? 1 : 0,
      'vpa': p.vpa,
      'ref': p.ref,
      'sender': header,
      'account_id': a?['id'],
      'sms_id': insert('sms', {'sender': header, 'body': body, 'at': epochMs(at)}),
      'dup_of': twin?['id'],
    };
    if (own != null) {
      return insert('txns', {
        ...row,
        'status': twin == null ? 'ignored' : 'dup',
        'own': 1,
        'name': '${p.inflow! ? 'From' : 'To'} ${accountLabel(own)}',
      });
    }
    if (!p.complete) return insert('txns', {...row, 'status': 'unread', 'name': 'Payee not found'});

    final parsedName = p.name.isNotEmpty ? p.name : payeeFromVpa(p.vpa);
    final (mid, name, rule, isYou) =
        transactions.merchant(p.vpa.isNotEmpty ? p.vpa.toLowerCase() : 'name:${parsedName.toLowerCase()}', parsedName);
    final (status, cat) = twin != null
        ? ('dup', null)
        : isYou
            ? ('ignored', null)
            : transactions.fresh(p.inflow!, rule);
    return insert('txns', {...row, 'status': status, 'cat': cat, 'name': name, 'merchant_id': mid, 'own': isYou ? 1 : 0});
  }

  /// The notification for a payment just captured, as Notices.kt posts it;
  /// null for rows that need no nudge (duplicates, own-account transfers).
  /// Known payee: its top categories file in 1 tap. New payee: Add details
  /// or Not an expense. Never more than 3 actions.
  Map<String, Object?>? captureNotice(int id) {
    final t = transactions.txn(id);
    if (t == null) return null;
    final amt = rupees(t.paise), open = 'txn:$id';
    switch (t.status) {
      case TxnStatus.needs:
        final known = !t.newPayee && t.sugg.isNotEmpty;
        final g = t.sugg.firstOrNull;
        return {
          'id': id,
          'channel': 'capture',
          'title': '$amt paid to ${t.name}',
          'text': !known
              ? 'New payee. What was it for?'
              : g!.why == 'saved'
                  ? 'Saved as ${g.cat.full}.'
                  : '${g.cat.full} ${g.why.replaceAll('×', '')} time${g.why == '1×' ? '' : 's'} before.',
          'route': open,
          'actions': [
            if (known)
              for (final s in t.sugg.take(2)) {'label': s.cat.full, 'cat': s.cat.key},
            {'label': 'Add details', 'route': open},
            if (!known) {'label': 'Not an expense', 'ignore': true},
          ],
        };
      case TxnStatus.filed:
        return {
          'id': id,
          'channel': 'capture',
          'title': '$amt to ${t.name} · ${t.catLabel}',
          'text': 'Filed by your rule for ${t.name}.',
          'route': open,
          'actions': [
            {'label': 'Undo', 'undo': true, 'rule': categories.ruleOf(id)},
          ],
        };
      case TxnStatus.credit:
        final m = transactions.refundMatch(t);
        return {
          'id': id,
          'channel': 'capture',
          'title': '$amt received from ${t.name}',
          'text': m != null ? 'Looks like a refund for ${m.name}. Tap to link it.' : 'Money in. Tap to say what it is.',
          'route': open,
          'actions': const [],
        };
      case TxnStatus.unread:
        return {
          'id': id,
          'channel': 'unread',
          'title': "Couldn't read an SMS from ${t.sender}",
          'text': '${rupees(t.paise)} found, not who it was to. Tap to fill in the gaps.',
          'route': open,
          'actions': const [],
        };
      case TxnStatus.dup || TxnStatus.ignored:
        return null;
    }
  }

  /// The daily check-in notification's words.
  ({bool pending, String title, String text, List<String> lines, String summary}) checkIn() {
    final q = transactions.queue(), at = now();
    if (q.isNotEmpty) {
      final needs = q.where((t) => t.status == TxnStatus.needs).toList();
      final hard = q.length - needs.length;
      final total = q.fold(0, (s, t) => s + t.paise);
      final oldest = q.map((t) => t.when).reduce((a, b) => a.isBefore(b) ? a : b);
      final names = q.map((t) => t.name).toSet().toList();
      return (
        pending: true,
        title: '${plural(q.length, 'payment')} need${q.length == 1 ? 's' : ''} details',
        text: '${names.take(2).join(', ')}${names.length > 2 ? ' and ${names.length - 2} more' : ''} · ${rupees(total, dec: false)}',
        lines: [
          for (final t in needs.take(3)) '${t.name}  ${rupees(t.paise)}',
          if (needs.length > 3) '+${needs.length - 3} more to categorise',
          if (hard > 0) '+$hard need a decision: duplicate or unreadable SMS',
        ],
        summary: sameDay(oldest, at) ? 'All from today' : 'Oldest from ${dow(oldest)}',
      );
    }
    final st = Summary(transactions.between(dayStart(at), dayStart(at).add(const Duration(days: 1))), transactions.txn);
    return (
      pending: false,
      title: 'All caught up today',
      text: '${st.payments == 0 ? '' : '${plural(st.payments, 'payment')} filed · ${rupees(st.spent, dec: false)} out. '}'
          'Paid anything in cash or from another account?',
      lines: const [],
      summary: '',
    );
  }

  // -------------------------------------------------------------------------
  // The phone

  /// Turns capture back on: asks for SMS access, then files what the inbox
  /// held. false: access refused.
  Future<bool> enableSms() async {
    if (!await platform.requestSmsPermission()) return false;
    turnOnSms(await platform.readInbox(inboxFrom, now: now()));
    return true;
  }

  /// Onboarding: asks for SMS access, then reads the last 90 days and finds
  /// the banks in them. null: access refused.
  Future<({List<Sms> inbox, List<Found> found})?> scanForOnboarding() async {
    final at = now();
    if (!await platform.requestSmsPermission()) return null;
    final inbox = await platform.readInbox(at.subtract(const Duration(days: 90)), now: at);
    return (inbox: inbox, found: scanInbox(inbox));
  }

  /// Wires the running app to the phone: SMS pushed in as they arrive, the
  /// inbox read again on launch and on every resume, the receiver switched
  /// on or off and the check-in alarm kept in step with Settings, and
  /// notification taps routed to [open] ('review', 'add' or `txn:<id>`).
  void start({required void Function(String route) open}) {
    if (!platform.isAndroid) return;
    platform.listen(
      onSms: (m) => _notifyCaptured(ingest(m.sender, m.body, m.at)),
      onAction: notificationAction,
      onRoute: open,
    );
    bool? capturing;
    var alarm = '';
    void push() {
      if (settings.captureOn != capturing) {
        capturing = settings.captureOn;
        platform.setCapturing(capturing!);
      }
      final on = settings.onboarded && settings.reminderOn, at = settings.reminderAt;
      if ('$on ${at.hour}:${at.minute}' != alarm) {
        alarm = '$on ${at.hour}:${at.minute}';
        platform.setReminder(on: on, hour: at.hour, minute: at.minute);
      }
    }

    changes.listen((_) => push());
    push();
    AppLifecycleListener(onResume: catchUp);
    catchUp();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final route = await platform.launchRoute();
      if (route != null && settings.onboarded) open(route);
    });
  }

  /// Reads the inbox from where the last read stopped. Notices SMS access
  /// taken away in Android settings.
  Future<void> catchUp() async {
    if (!platform.isAndroid || !settings.onboarded || !settings.smsOn) return;
    if (!await platform.hasSmsPermission()) return settings.smsOff();
    fileInbox(await platform.readInbox(inboxFrom));
  }

  /// The UI-less run the check-in alarm starts: word the notification from
  /// the ledger, hand it to Android to post.
  Future<void> postReminder() async {
    try {
      final c = checkIn();
      await platform.notifyReminder({
        'pending': c.pending,
        'title': c.title,
        'text': c.text,
        'lines': c.lines,
        'summary': c.summary,
      });
    } finally {
      await platform.done();
    }
  }

  /// The UI-less run SmsReceiver starts for an SMS that arrives with the app
  /// closed: file it, notify, then tell Android this engine can go.
  Future<void> captureOne() async {
    try {
      final m = await platform.pending();
      if (m != null) {
        final sms = PlatformService.smsFrom(m);
        await _notifyCaptured(ingest(sms.sender, sms.body, sms.at));
      }
    } finally {
      await platform.done();
    }
  }

  /// The UI-less run for a capture notification's button with the app closed.
  Future<void> actionOne() async {
    try {
      final a = await platform.pending();
      if (a != null) await notificationAction(a);
    } finally {
      await platform.done();
    }
  }

  Future<void> _notifyCaptured(int? id) async {
    final n = id == null ? null : captureNotice(id);
    if (n != null) await platform.notifyCapture(n);
  }

  /// A capture notification's button: file in a category (then "Filed ·
  /// Undo" for 8 s), Not an expense, or Undo (the original prompt again).
  Future<void> notificationAction(Map<Object?, Object?> a) async {
    final id = a['id'] as int;
    final t = transactions.txn(id);
    if (t == null) return;
    if (a['undo'] == true) {
      transactions.unfile(id, rule: a['rule'] as String?);
      return _notifyCaptured(id);
    }
    if (a['ignore'] == true) {
      transactions.ignore(id);
      return platform.notifyCapture({'id': id, 'cancel': true});
    }
    final cat = catOf(a['cat'] as String?);
    if (cat == null || t.status != TxnStatus.needs) return;
    final rule = categories.ruleOf(id);
    transactions.file(id, cat);
    await platform.notifyCapture({
      'id': id,
      'channel': 'capture',
      'title': 'Filed · ${t.name} as ${cat.full}',
      'text': rupees(t.paise),
      'route': 'txn:$id',
      'timeout': 8000,
      'actions': [
        {'label': 'Undo', 'undo': true, 'rule': rule},
      ],
    });
  }
}
