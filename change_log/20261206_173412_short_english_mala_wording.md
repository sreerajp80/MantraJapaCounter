# Change log: Short English mala wording and Malayalam chants word

Implements plan: `plans/20261206_172559_short_english_mala_wording.md` (Part 1 and Part 2)

## What changed

**Part 1, English: `<number> malas`.** English now uses the same short style as Malayalam.

| Place | Before | After |
|-------|--------|-------|
| Counting card, Lifetime / Session | `0 malas done · 17 in` | `0 malas` |
| Counting card, Daily (with goal) | `0 / 10 malas done` | `0/10 malas` |
| Home card | `chants · 0 malas done · 17 in`, `0 / 10 malas done` | `chants · 0 malas`, `0/10 malas` |
| History | `0 malas done · 17 in` | `0 malas` |

- One finished mala reads `1 mala`. The number is still finished malas only.
- The "in" part is hidden by leaving `malaChantsIn` empty, as in Malayalam. Sanskrit is now
  the only language that shows it.

**Part 2, Malayalam counting cards: `ജപം`.** `17 ജപങ്ങൾ` → `17 ജപം`, `17/1080 ജപങ്ങൾ` →
`17/1080 ജപം`. Only `unitChants` changed, which only these three cards use; the home card and
History keep `ജപങ്ങൾ`.

## Files

| File | Change |
|------|--------|
| `lib/l10n/app_en.arb` | `malasDone` → `{count, plural, =1{1 mala} other{{count} malas}}`, `malaGoalDone` → `{done}/{target} malas`, `malaChantsIn` → empty; three `@` descriptions updated. |
| `lib/l10n/app_ml.arb` | `unitChants` → `ജപം`. |
| `lib/l10n/app_localizations*.dart` | Regenerated with `flutter gen-l10n`. |
| `lib/core/utils/mala_text.dart`, `lib/screens/counting_screen.dart` | Comments only: examples use the new wording. |
| `lib/screens/history/history_day_group.dart`, `lib/widgets/counter_card.dart` | Comments only (one line each); they also quoted the old wording. Not listed in the plan, no code change. |
| `test/core/utils/mala_text_test.dart` | English expectations use the new text. The two-part path is now tested with Sanskrit. |
| `test/widgets/goldens/counter_card_normal.png`, `counter_card_locked.png`, `counter_card_goal_reached.png` | Regenerated; only the English mala text changed. |

## Checks

- `flutter gen-l10n`, `dart format .`: done.
- `flutter analyze`: no issues.
- `flutter test`: all 504 tests pass.
- On a phone (dev flavor, 720 x 1600): English home card, counting cards and History show the
  new text; Malayalam counting cards show `17 ജപം` and `0 മാല`. Gradle daemons stopped.

## Found during the phone check (not fixed here)

After the earlier session had set the dev app back to System default (saved language removed,
English on screen), the app opened in Malayalam again after the next reinstall, with
`app_language_code = ml` saved. The cause is not known. After setting System default again and
a full app restart, the setting stayed. `SettingsRepository.setLanguageCode` removes the key as
expected, so this may be a test-device or timing effect; it was not seen again.

## Security impact

None. Text only.
