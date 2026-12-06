import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mantra_japa_counter/core/utils/mala_text.dart';
import 'package:mantra_japa_counter/l10n/app_localizations.dart';

void main() {
  final l = lookupAppLocalizations(const Locale('en'));

  group('malaDoneText (English: finished malas only)', () {
    test('0 chants → 0 malas', () {
      expect(malaDoneText(l, 0, 108), '0 malas');
    });

    test('17 chants is not a finished mala', () {
      expect(malaDoneText(l, 17, 108), '0 malas');
    });

    test('exactly one mala → 1 mala (singular)', () {
      expect(malaDoneText(l, 108, 108), '1 mala');
    });

    test('one mala and 15 more still shows finished malas only', () {
      expect(malaDoneText(l, 123, 108), '1 mala');
    });

    test('uses the counter\'s own mala count', () {
      expect(malaDoneText(l, 27, 10), '2 malas');
    });

    test('no mala count → empty text', () {
      expect(malaDoneText(l, 15, 0), '');
    });

    test('negative count is treated as 0', () {
      expect(malaDoneText(l, -5, 108), '0 malas');
    });
  });

  group('malaDoneParts', () {
    test('English has one part, no "in" part', () {
      expect(malaDoneParts(l, 15, 108), ['0 malas']);
    });

    test('no mala count → no parts', () {
      expect(malaDoneParts(l, 15, 0), isEmpty);
    });
  });

  group('Sanskrit (keeps the unfinished mala part)', () {
    final sa = lookupAppLocalizations(const Locale('sa'));

    test('two parts when a mala is started', () {
      expect(malaDoneParts(sa, 15, 108), [
        sa.malasDone(0),
        sa.malaChantsIn(15),
      ]);
      expect(
        malaDoneText(sa, 123, 108),
        '${sa.malasDone(1)} · ${sa.malaChantsIn(15)}',
      );
    });

    test('one part when no mala is started', () {
      expect(malaDoneParts(sa, 216, 108), [sa.malasDone(2)]);
    });

    test('stored split', () {
      expect(
        malaSplitText(sa, 0, 42),
        '${sa.malasDone(0)} · ${sa.malaChantsIn(42)}',
      );
      expect(malaSplitText(sa, 2, 0), sa.malasDone(2));
    });
  });

  group('malaSplitText', () {
    test('uses the stored split as is', () {
      expect(malaSplitText(l, 2, 0), '2 malas');
      expect(malaSplitText(l, 0, 42), '0 malas');
    });
  });

  group('malaGoalText', () {
    test('done side counts finished malas only', () {
      expect(malaGoalText(l, 15, 1080, 108), '0/10 malas');
      expect(malaGoalText(l, 216, 1080, 108), '2/10 malas');
    });

    test('target rounds up so a goal of 1,000 asks for 10 malas', () {
      expect(malaGoalText(l, 0, 1000, 108), '0/10 malas');
    });

    test('no mala count → empty text', () {
      expect(malaGoalText(l, 15, 1080, 0), '');
    });
  });

  group('Malayalam (short wording, no "in" part)', () {
    final ml = lookupAppLocalizations(const Locale('ml'));

    test('finished malas only', () {
      expect(malaDoneText(ml, 17, 108), '0 മാല');
      expect(malaDoneText(ml, 123, 108), '1 മാല');
      expect(malaDoneParts(ml, 17, 108), ['0 മാല']);
      expect(malaSplitText(ml, 2, 34), '2 മാല');
    });

    test('goal', () {
      expect(malaGoalText(ml, 17, 1080, 108), '0/10 മാല');
    });
  });

  group('durationText', () {
    test('under a minute shows seconds', () {
      expect(durationText(l, 45000), '45 s');
      expect(durationText(l, 0), '0 s');
    });

    test('minutes', () {
      expect(durationText(l, 60000), '1 min');
      expect(durationText(l, 12 * 60000 + 30000), '12 min');
    });

    test('hours and minutes', () {
      expect(durationText(l, 65 * 60000), '1 h 5 min');
    });
  });
}
