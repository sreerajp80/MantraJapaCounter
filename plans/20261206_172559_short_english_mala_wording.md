# Short English mala wording ("<number> malas")

**Status:** completed

## What the issue is

After the Malayalam text was shortened to `0 മാല` (`plans/20261206_170853_malayalam_counting_fit.md`,
Amendment 2), the English counting cards still read `0 malas done · 17 in` and
`0 / 10 malas done`. The user wants English to use the same short style: `<number> malas`.

## The change (English only)

| Place | Before | After |
|-------|--------|-------|
| Counting card, Lifetime / Session | `0 malas done · 17 in` | `0 malas` |
| Counting card, Daily (with goal) | `0 / 10 malas done` | `0/10 malas` |
| Home card, big line | `chants · 0 malas done · 17 in` | `chants · 0 malas` |
| Home card, today / lifetime (with goal) | `0 / 10 malas done` | `0/10 malas` |
| History day row / session row | `0 malas done · 17 in` | `0 malas` |

- One finished mala reads `1 mala` (singular); other numbers read `N malas`.
- The number is still finished malas only (17 chants → `0 malas`). The chants in the
  unfinished mala are no longer shown in English; on the counting screen the circle already
  shows them ("of one hundred eight", "91 beads remain").
- `0/10` has no spaces, to match the chants side (`17/1080 chants`) and Malayalam (`0/10 മാല`).
- The keys are shared, so the same text shows on every screen (like Malayalam).
- **Sanskrit does not change** (it fits on one line today). It is now the only language that
  shows the "in" part.

## Files to change

| File | Change |
|------|--------|
| `lib/l10n/app_en.arb` | `malasDone` → `{count, plural, =1{1 mala} other{{count} malas}}`; `malaGoalDone` → `{done}/{target} malas`; `malaChantsIn` → empty (hides the "in" part, same as Malayalam). Update the three `@` descriptions so their examples match. |
| `lib/l10n/app_localizations*.dart` | Regenerated with `flutter gen-l10n`. |
| `lib/core/utils/mala_text.dart` | Doc comments only: examples change to the new wording. No logic change. |
| `lib/screens/counting_screen.dart` | Comments only (examples in `_footer` / `_FooterStat`). No logic change. |
| `test/core/utils/mala_text_test.dart` | English expectations change to the new text. The two-part ("in") path keeps its tests, now with Sanskrit, the language that still uses it. |
| `test/widgets/goldens/counter_card_normal.png`, `counter_card_locked.png`, `counter_card_goal_reached.png` | Regenerated with `--update-goldens`; only the English mala text changes. |

## Steps

1. Edit `app_en.arb`, run `flutter gen-l10n`.
2. Update comments and the tests.
3. `dart format .`, `flutter analyze`, `flutter test`; check the 3 golden failures show only
   the mala text change, then refresh them.
4. Build the dev flavor, check English on the phone (home card, counting cards, History).
   Stop the Gradle daemons.
5. Write the change log.

## Risks

- `0 malas` drops the word "done". Since the number now counts finished malas only, it is
  correct, but a new user could still wonder whether a started mala counts. The circle on the
  counting screen shows progress inside the mala, which answers that.
- English and Sanskrit now differ in detail (Sanskrit keeps the "in" part). Sanskrit can be
  shortened the same way later if wanted.

## Part 2: shorter Malayalam chants word on the counting cards (user's request)

The Malayalam counting cards read `17 ജപങ്ങൾ` (plural "chants"). The user wants the shorter
`17 ജപം`.

| Card | Before | After |
|------|--------|-------|
| Lifetime / Session | `17 ജപങ്ങൾ` | `17 ജപം` |
| Daily | `17/1080 ജപങ്ങൾ` | `17/1080 ജപം` |

- Key `unitChants` in `lib/l10n/app_ml.arb`: `ജപങ്ങൾ` → `ജപം`. A space stays between the
  number and the word, the same as `0 മാല`.
- `unitChants` is used only by these three counting cards, so no other screen changes. The home
  card and History keep `ജപങ്ങൾ` (other keys).
- Extra file: `lib/l10n/app_ml.arb` (plus the regenerated `app_localizations_ml.dart`). No test
  checks this word; the phone check in step 4 also covers Malayalam.

## Security impact

None. Text only.
