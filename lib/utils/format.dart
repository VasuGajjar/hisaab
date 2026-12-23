// Pure Dart formatting: money in the chosen currency, dates, typed amounts.

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// en_IN grouping: last three digits, then pairs. 125000 → "1,25,000".
String groupIN(int n) {
  final s = n.abs().toString();
  final sign = n < 0 ? '-' : '';
  if (s.length <= 3) return '$sign$s';
  final head = s.substring(0, s.length - 3);
  final b = StringBuffer();
  for (var i = 0; i < head.length; i++) {
    if (i > 0 && (head.length - i).isEven) b.write(',');
    b.write(head[i]);
  }
  return '$sign$b,${s.substring(s.length - 3)}';
}

/// Thousands grouping: 125000 → "125,000".
String group3(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '$b';
}

/// What amounts are shown in. Only the symbol and grouping change: amounts
/// are stored in hundredths ("paise") and never converted.
class Currency {
  const Currency(this.code, this.symbol, this.name, {this.lakh = false});
  final String code, name;

  /// Written before the amount, with a space when it's letters: "AED ".
  final String symbol;

  /// en_IN grouping (1,25,000) rather than 125,000.
  final bool lakh;

  /// "₹ INR", or just "AED" when the code is the symbol.
  String get tag => symbol.trim() == code ? code : '${symbol.trim()} $code';
}

const currencies = [
  Currency('INR', '₹', 'Indian rupee', lakh: true),
  Currency('USD', r'$', 'US dollar'),
  Currency('EUR', '€', 'Euro'),
  Currency('GBP', '£', 'British pound'),
  Currency('AED', 'AED ', 'UAE dirham'),
  Currency('SGD', r'S$', 'Singapore dollar'),
  Currency('AUD', r'A$', 'Australian dollar'),
  Currency('CAD', r'C$', 'Canadian dollar'),
  Currency('NZD', r'NZ$', 'New Zealand dollar'),
];

/// [code]'s currency; rupees for none, or one this build doesn't know.
Currency currencyOf(String? code) => currencies.firstWhere((c) => c.code == code, orElse: () => currencies.first);

/// The currency every amount is shown in. SettingsRepository sets it.
Currency currency = currencies.first;

/// Grouped the chosen currency's way.
String group(int n) => currency.lakh ? groupIN(n) : group3(n);

/// Paise → ("14,366", ".90").
(String, String) money(int paise) =>
    (group(paise.abs() ~/ 100), '.${pad2(paise.abs() % 100)}');

/// Paise → "₹1,326.40", in the chosen currency.
String rupees(int paise, {bool dec = true}) {
  final (i, d) = money(paise);
  return '${currency.symbol}$i${dec ? d : ''}';
}

String time12(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${pad2(t.minute)} ${t.hour < 12 ? 'am' : 'pm'}';
}

/// Two digits: 7 → "07".
String pad2(int n) => n.toString().padLeft(2, '0');

/// A time as the 24-hour clock shows it: "09:05".
String hm24(DateTime t) => '${pad2(t.hour)}:${pad2(t.minute)}';

/// "08 Nov".
String dayMon(DateTime t) => '${pad2(t.day)} ${_months[t.month - 1]}';

/// "Sun 08 Nov".
String dowDayMon(DateTime t) => '${_days[t.weekday - 1]} ${dayMon(t)}';

/// "08-11-26", as bank SMS write it.
String smsDate(DateTime t) => '${pad2(t.day)}-${pad2(t.month)}-${pad2(t.year % 100)}';

const _monthsFull = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// "November".
String monthName(DateTime t) => _monthsFull[t.month - 1];

/// "Nov".
String monthShort(DateTime t) => _months[t.month - 1];

/// "Sun".
String dow(DateTime t) => _days[t.weekday - 1];

DateTime monthStart(DateTime t) => DateTime(t.year, t.month);
DateTime nextMonth(DateTime t) => DateTime(t.year, t.month + 1);
DateTime dayStart(DateTime t) => DateTime(t.year, t.month, t.day);
bool sameDay(DateTime a, DateTime b) => dayStart(a) == dayStart(b);

/// Whether [s] is an amount as it's typed: at most 7 rupee digits, one '.',
/// 2 decimals, no leading zeros. "" and "12." are fine on the way.
bool amountOk(String s) => RegExp(r'^(0|[1-9]\d{0,6})?(\.\d{0,2})?$').hasMatch(s);

/// A typed amount → paise. "12.5" → 1250.
int amountPaise(String s) {
  if (s.isEmpty) return 0;
  final p = s.split('.');
  final r = int.parse(p[0]);
  final d = p.length > 1 ? p[1].padRight(2, '0') : '00';
  return r * 100 + int.parse(d);
}

/// "1.2k", "450", "".
String kShort(int paise) {
  final r = paise / 100;
  if (r <= 0) return '';
  if (r >= 100000) return '${(r / 100000).toStringAsFixed(1)}L';
  if (r >= 1000) return '${(r / 1000).toStringAsFixed(1)}k';
  return r.round().toString();
}

/// "1 payment", "3 payments".
String plural(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

/// "2026-11-08", for file names.
String ymd(DateTime d) => '${d.year}-${pad2(d.month)}-${pad2(d.day)}';

/// Paise → "₹1,326.40", or "₹1,326" when there are no paise.
String amt(int paise) => rupees(paise, dec: paise % 100 != 0);

/// A time of day, "9:30 pm".
String hm12(int hour, int minute) => time12(DateTime(2026, 1, 1, hour, minute));

/// "Today", "Yesterday", else "Fri 06 Nov" (with the year for another one).
String dayName(DateTime d, DateTime now) => switch ((dayStart(now).difference(dayStart(d)).inHours / 24).round()) {
  0 => 'Today',
  1 => 'Yesterday',
  _ => d.year == now.year ? dowDayMon(d) : '${dowDayMon(d)} ${d.year}',
};

/// Whole units, no paise: 250 → "₹250".
String whole(int n) => rupees(n * 100, dec: false);
