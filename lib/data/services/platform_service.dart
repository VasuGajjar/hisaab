// The Android side: permissions, files, links, the SMS inbox, and the
// notification and alarm plumbing (android/.../SmsReceiver.kt, Notices.kt,
// Reminder.kt and MainActivity.kt hold the other end). Off Android (tests,
// desktop runs) a sample inbox stands in, in debug only.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tracker/data/services/sms_parser.dart';
import 'package:tracker/utils/format.dart';

class PlatformService {
  static const _ch = MethodChannel('hisaab/capture');

  /// Whether the Android side is there at all.
  final isAndroid = !kIsWeb && Platform.isAndroid;

  /// Asks for RECEIVE_SMS and READ_SMS. Off Android: granted, for the sample inbox.
  Future<bool> requestSmsPermission() async =>
      !isAndroid || (await _ch.invokeMethod<bool>('requestPermission', 'sms') ?? false);

  /// Asks to post notifications (a runtime permission from Android 13).
  Future<bool> requestNotificationPermission() async =>
      !isAndroid || (await _ch.invokeMethod<bool>('requestPermission', 'notifications') ?? false);

  /// Whether SMS access is still granted (it can be taken away in Android settings).
  Future<bool> hasSmsPermission() async => await _ch.invokeMethod<bool>('hasPermission', 'sms') ?? false;

  /// Saves [bytes] where the user picks (Android's "Save as"). false: cancelled
  /// or not on Android.
  Future<bool> saveFile(String name, Uint8List bytes, {String type = 'text/csv'}) async =>
      isAndroid && (await _ch.invokeMethod<bool>('saveFile', {'name': name, 'bytes': bytes, 'type': type}) ?? false);

  /// A file the user picks (Android's "Open"), read whole. null: cancelled or
  /// not on Android.
  Future<Uint8List?> openFile() async => isAndroid ? _ch.invokeMethod<Uint8List>('openFile') : null;

  /// Hands [url] to the app that opens it (browser, mail); Hisaab itself stays
  /// offline. false: no app took it, or not on Android.
  Future<bool> openUrl(String url) async => isAndroid && (await _ch.invokeMethod<bool>('openUrl', url) ?? false);

  /// The installed version, like 1.0.0. null off Android.
  Future<String?> appVersion() async => isAndroid ? _ch.invokeMethod<String>('appVersion') : null;

  /// Inbox SMS received from [since] on that mention an amount, oldest first.
  /// Which of them are bank payments is the ledger's call.
  Future<List<Sms>> readInbox(DateTime since, {DateTime? now}) async {
    if (!isAndroid) {
      return kDebugMode ? sampleInbox(now ?? DateTime.now()).where((s) => !s.at.isBefore(since)).toList() : const [];
    }
    final rows = await _ch.invokeListMethod<Map<Object?, Object?>>('inbox', {'since': since.millisecondsSinceEpoch});
    return [for (final r in rows ?? const <Map<Object?, Object?>>[]) smsFrom(r)];
  }

  /// An SMS as Android hands it over.
  static Sms smsFrom(Map<Object?, Object?> m) =>
      (sender: m['sender'] as String, body: m['body'] as String, at: DateTime.fromMillisecondsSinceEpoch(m['at'] as int));

  /// Routes what Android pushes while the app runs: [onSms] an SMS that
  /// arrived, [onAction] a capture notification's button, [onRoute] a tap.
  void listen({
    required Future<void> Function(Sms sms) onSms,
    required Future<void> Function(Map<Object?, Object?> action) onAction,
    required void Function(String route) onRoute,
  }) {
    _ch.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'sms':
          await onSms(smsFrom(call.arguments as Map<Object?, Object?>));
        case 'action':
          await onAction(call.arguments as Map<Object?, Object?>);
        case 'route':
          onRoute(call.arguments as String);
      }
    });
  }

  /// Switches the SMS receiver on or off.
  Future<void> setCapturing(bool on) => _ch.invokeMethod('capture', on);

  /// Sets (or cancels) the daily check-in alarm.
  Future<void> setReminder({required bool on, required int hour, required int minute}) =>
      _ch.invokeMethod('reminder', {'on': on, 'hour': hour, 'minute': minute});

  /// The route a notification tap launched the app with, if any.
  Future<String?> launchRoute() => _ch.invokeMethod<String>('launchRoute');

  /// Posts, replaces or cancels a capture notification.
  Future<void> notifyCapture(Map<String, Object?> notice) => _ch.invokeMethod('notifyCapture', notice);

  /// Posts the daily check-in notification.
  Future<void> notifyReminder(Map<String, Object?> words) => _ch.invokeMethod('notify', words);

  /// What a UI-less run was started for: the SMS that arrived, or the
  /// notification button that was tapped.
  Future<Map<Object?, Object?>?> pending() => _ch.invokeMapMethod<Object?, Object?>('pending');

  /// Tells Android this UI-less run can end.
  Future<void> done() => _ch.invokeMethod('done');
}


/// A week of a typical inbox up to [now]: HDFC and ICICI payments in three
/// bank formats, an Amazon Pay echo, an own-account transfer, an IMPS SMS
/// the parser can't fully read, and an OTP and a personal SMS to skip.
List<Sms> sampleInbox(DateTime now) {
  DateTime d(int ago, int h, int m) => DateTime(now.year, now.month, now.day - ago, h, m);
  String yy(DateTime t) => '${t.year % 100}'.padLeft(2, '0');
  Sms hdfc(DateTime at, String body) => (sender: 'VM-HDFCBK', body: body, at: at);
  Sms icici(DateTime at, String body) => (sender: 'VK-ICICIB', body: body, at: at);
  Sms upi(DateTime at, String rs, String dir, String vpa, String ref) => hdfc(at,
      'Rs.$rs ${dir == 'to' ? 'debited from' : 'credited to'} A/c XX1111 on ${smsDate(at)} $dir VPA $vpa. UPI Ref $ref.');

  final imps = d(2, 18, 12), own = d(1, 11, 0), bb = d(1, 20, 47), uber = d(0, 9, 20);
  return [
    upi(d(6, 16, 40), '1499.00', 'to', 'myntra@icici', '630600000001'),
    upi(d(5, 20, 15), '386.00', 'to', 'swiggy@icici', '630700000002'),
    upi(d(3, 13, 5), '412.00', 'to', 'swiggy@icici', '630900000003'),
    hdfc(d(3, 18, 30), '123456 is your OTP for txn of Rs.2,500.00 at AMAZON on HDFC Bank card XX1111. Do not share.'),
    hdfc(imps,
        'Your a/c no. XXXXXXXX1111 is debited for Rs.2150.00 on ${smsDate(imps)} '
        'and a/c linked to mobile 9XXXXXX000 credited (IMPS Ref no 631000000004).'),
    (sender: '+919800000001', body: 'Reached home. Call you at 8?', at: d(2, 19, 0)),
    hdfc(own, 'Rs.5000.00 debited from A/c XX1111 on ${smsDate(own)} to A/c XX2222. IMPS Ref 631200000017.'),
    icici(own.add(const Duration(minutes: 1)),
        'Dear Customer, Acct XX2222 is credited with Rs 5000.00 on ${dayMon(own).replaceAll(' ', '-')}-${yy(own)} from A/c XX1111. IMPS Ref 631200000017.'),
    upi(d(1, 15, 18), '1499.00', 'from', 'myntra@icici', '631200000018'),
    upi(d(1, 18, 2), '60.00', 'to', 'q000000113@ybl', '631200000019'),
    upi(d(1, 19, 30), '299.00', 'to', 'zomato@ptybl', '631200000020'),
    (sender: 'AX-AMZPAY', body: 'Paid Rs.299.00 to Zomato using Amazon Pay UPI from HDFC Bank XX1111. Ref 631200000020.', at: d(1, 19, 31)),
    icici(bb,
        'ICICI Bank Acct XX2222 debited for Rs 1326.40 on ${dayMon(bb).replaceAll(' ', '-')}-${yy(bb)}; BIGBASKET credited. UPI:631200000021. Call 18002662 for dispute.'),
    hdfc(uber,
        'Sent Rs.212.00\nFrom HDFC Bank A/C *1111\nTo UBER INDIA\nOn ${smsDate(uber).replaceAll('-', '/')}\nRef 631200000006\nNot You?\nCall 18002586161/SMS BLOCK UPI to 7308080808'),
    upi(d(0, 10, 5), '1200.00', 'from', 'asha.k@okhdfcbank', '631200000007'),
    upi(d(0, 12, 10), '180.00', 'to', 'chaipoint@axisbank', '631200000009'),
    upi(d(0, 13, 42), '450.00', 'to', 'swiggy@icici', '631200000008'),
  ].where((s) => !s.at.isAfter(now)).toList();
}
