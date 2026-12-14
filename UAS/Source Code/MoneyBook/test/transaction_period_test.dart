import 'package:flutter_test/flutter_test.dart';
import 'package:moneybook_personal/domain/transaction_period.dart';
import 'package:moneybook_personal/presentation/rupiah_field.dart';
import 'package:flutter/services.dart';

void main() {
  test('week starts Monday and crosses the end of a year', () {
    final period = TransactionPeriod.week(DateTime(2027, 1, 1));
    expect(period.start, DateTime(2026, 12, 28));
    expect(period.lastDay, DateTime(2027, 1, 3));
    expect(period.contains(DateTime(2027, 1, 3, 23, 59)), isTrue);
    expect(period.contains(DateTime(2027, 1, 4)), isFalse);
    expect(period.shift(1).start, DateTime(2027, 1, 4));
  });

  test('month, year and a one-day leap-year range include the final day', () {
    final leapDay = DateTime(2028, 2, 29, 14);
    expect(TransactionPeriod.month(leapDay).contains(leapDay), isTrue);
    expect(TransactionPeriod.year(leapDay).lastDay, DateTime(2028, 12, 31));
    final singleDay = TransactionPeriod.custom(leapDay, leapDay);
    expect(singleDay.contains(leapDay), isTrue);
    expect(singleDay.contains(DateTime(2028, 3, 1)), isFalse);
  });

  test('rolling presets include today and handle month ends', () {
    final today = DateTime(2028, 3, 31);
    final week = TransactionPeriod.recentDays(today, 7);
    expect(week.start, DateTime(2028, 3, 25));
    expect(week.lastDay, today);
    expect(TransactionPeriod.recentMonth(today).start, DateTime(2028, 2, 29));
  });

  test('rupiah formatter groups pasted digits and stores the original amount', () {
    final formatted = const RupiahInput().formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: 'Rp 1520000',
        selection: TextSelection.collapsed(offset: 10)),
    );
    expect(formatted.text, '1.520.000');
    expect(rupiahAmount(formatted.text), 1520000);
  });
}
