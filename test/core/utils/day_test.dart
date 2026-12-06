import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mantra_japa_counter/core/utils/day.dart';

void main() {
  group('isEarlierLocalDay', () {
    int ms(int y, int m, int d, [int h = 0, int min = 0]) =>
        DateTime(y, m, d, h, min).millisecondsSinceEpoch;

    test('same day is not earlier', () {
      expect(
        isEarlierLocalDay(ms(2026, 10, 6, 0, 1), ms(2026, 10, 6, 23)),
        isFalse,
      );
    });

    test('one minute before midnight is earlier', () {
      expect(
        isEarlierLocalDay(ms(2026, 10, 5, 23, 59), ms(2026, 10, 6)),
        isTrue,
      );
    });

    test('a later day is not earlier', () {
      expect(isEarlierLocalDay(ms(2026, 10, 7), ms(2026, 10, 6)), isFalse);
    });

    test('across a month and year change', () {
      expect(
        isEarlierLocalDay(ms(2026, 12, 31, 22), ms(2027, 1, 1, 1)),
        isTrue,
      );
    });
  });

  group('localDayKey', () {
    test('is a padded year-month-day key in local time', () {
      expect(
        localDayKey(DateTime(2025, 1, 6, 23, 59).millisecondsSinceEpoch),
        '2025-01-06',
      );
      expect(
        localDayKey(DateTime(2025, 11, 30).millisecondsSinceEpoch),
        '2025-11-30',
      );
    });
  });

  group('formatDayHeading', () {
    setUpAll(() async {
      await initializeDateFormatting('en');
      await initializeDateFormatting('ml');
    });

    test('English', () {
      expect(formatDayHeading(DateTime(2025, 1, 6), 'en'), 'Jan 6, 2025');
    });

    test('Malayalam uses Malayalam month names', () {
      final text = formatDayHeading(DateTime(2025, 1, 6), 'ml');
      expect(text, isNot(contains('Jan')));
      expect(text, contains('2025'));
    });

    test('Sanskrit falls back to English (intl has no Sanskrit dates)', () {
      expect(formatDayHeading(DateTime(2025, 1, 6), 'sa'), 'Jan 6, 2025');
    });
  });
}
