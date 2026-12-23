import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/utils/format.dart';

void main() {
  test('en_IN grouping', () {
    expect(groupIN(0), '0');
    expect(groupIN(999), '999');
    expect(groupIN(1000), '1,000');
    expect(groupIN(125000), '1,25,000');
    expect(groupIN(1234567), '12,34,567');
    expect(groupIN(-14366), '-14,366');
    expect(rupees(132640), '₹1,326.40');
    expect(rupees(1436690, dec: false), '₹14,366');
  });

  test('currencies: symbol and grouping change, amounts do not', () {
    addTearDown(() => currency = currencies.first);
    expect(group3(0), '0');
    expect(group3(999), '999');
    expect(group3(1234567), '1,234,567');
    expect(group3(-125000), '-125,000');
    expect(currencyOf(null).code, 'INR');
    expect(currencyOf('XYZ').code, 'INR'); // one a later build dropped
    expect((currencyOf('INR').tag, currencyOf('AED').tag), ('₹ INR', 'AED'));
    currency = currencyOf('USD');
    expect(rupees(12500000), r'$125,000.00');
    expect(money(132640), ('1,326', '.40'));
    currency = currencyOf('AED');
    expect(rupees(45000, dec: false), 'AED 450');
  });

  test('dates', () {
    final t = DateTime(2026, 11, 8, 13, 42);
    expect(time12(t), '1:42 pm');
    expect(time12(DateTime(2026, 11, 8, 0, 5)), '12:05 am');
    expect(dowDayMon(t), 'Sun 08 Nov');
    expect(smsDate(t), '08-11-26');
    expect(ymd(t), '2026-11-08');
    expect(ymd(DateTime(2026, 1, 5)), '2026-01-05');
    expect(hm24(t), '13:42');
    expect(hm24(DateTime(2026, 11, 8, 0, 5)), '00:05');
  });

  test('padding and plurals', () {
    expect(
      [
        for (final n in [0, 7, 10, 59]) pad2(n),
      ],
      ['00', '07', '10', '59'],
    );
    expect(
      [
        for (final n in [0, 1, 2]) plural(n, 'payment'),
      ],
      ['0 payments', '1 payment', '2 payments'],
    );
  });

  test('typed amounts', () {
    for (final ok in ['', '0', '120', '.5', '12.', '12.34', '1234567']) {
      expect(amountOk(ok), isTrue, reason: ok);
    }
    for (final bad in ['012', '12.345', '1.2.3', '12345678', '1,200', '-5']) {
      expect(amountOk(bad), isFalse, reason: bad);
    }
    expect(amountPaise(''), 0);
    expect(amountPaise('120'), 12000);
    expect(amountPaise('12.5'), 1250);
    expect(amountPaise('12.'), 1200);
  });
}
