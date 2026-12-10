// Settings: onboarding, SMS access, the daily check-in, currency and filing.
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:tracker/data/repositories/repository.dart';
import 'package:tracker/data/services/ledger_database.dart';
import 'package:tracker/data/services/platform_service.dart';
import 'package:tracker/utils/format.dart';

class SettingsRepository extends Repository {
  SettingsRepository(super.database, this._platform);

  final PlatformService _platform;

  bool get onboarded => getSetting('onboarded') == '1';
  bool get smsOn => getSetting('sms') == '1';

  /// SMS access was taken away (in Android settings).
  void smsOff() => setSetting('sms', 0);

  /// Whether the SMS receiver should pass anything on: after onboarding,
  /// with SMS on.
  bool get captureOn => onboarded && smsOn;

  bool get reminderOn => getSetting('remind') != '0';
  set reminderOn(bool v) => setSetting('remind', v ? 1 : 0);

  TimeOfDay get reminderAt {
    final [h, m] = (getSetting('remindAt') ?? '21:30').split(':').map(int.parse).toList();
    return TimeOfDay(hour: h, minute: m);
  }

  set reminderAt(TimeOfDay t) => setSetting('remindAt', '${t.hour}:${t.minute}');

  /// Amounts are shown in the chosen currency (see [currency]): the
  /// formatting is global, so the background capture's notifications match.
  void loadCurrency() => currency = currencyOf(getSetting('currency'));

  void setCurrency(Currency c) {
    currency = c;
    setSetting('currency', c.code);
  }

  /// File payees with a remembered category on capture: 0 taps.
  bool get autoFile => getSetting('autoFile') == '1';
  set autoFile(bool v) => setSetting('autoFile', v ? 1 : 0);

  bool get keepRaw => getSetting('keepRaw') != '0';
  set keepRaw(bool v) {
    putSetting('keepRaw', v ? 1 : 0);
    purgeRaw();
    notify();
  }

  /// Raw SMS go after 30 days, or at once with keepRaw off. Unreadable ones
  /// stay until filled in: the SMS is all there is.
  void purgeRaw() => db.execute(
        "DELETE FROM sms WHERE at < ? AND id NOT IN (SELECT sms_id FROM txns WHERE status = 'unread' AND sms_id IS NOT NULL)",
        [keepRaw ? epochMs(now().subtract(const Duration(days: 30))) : 1 << 62],
      );

  /// Asks to post notifications; the reminder can't show without them.
  Future<bool> requestNotifications() => _platform.requestNotificationPermission();

  /// The installed version, like 1.0.0. null off Android.
  Future<String?> appVersion() => _platform.appVersion();

  /// Opens [url] in the browser or mail app. false: nothing took it.
  Future<bool> openUrl(String url) => _platform.openUrl(url);
}
