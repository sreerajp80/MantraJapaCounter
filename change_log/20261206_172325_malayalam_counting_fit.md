# Change log: Make the counting screen fit long Malayalam text

Implements plan: `plans/20261206_170853_malayalam_counting_fit.md` (including its note and
Amendment 2)

## What changed

1. **Top bar no longer overflows.** In Malayalam, the paused pill ("താൽക്കാലികം · 01:20")
   made the top bar 13 px too wide on a 720 px phone (77 px on the 360-wide test screen). The
   pill now sits in a `Flexible` with 8 px gaps and its text scales down only if space runs
   out. The wide letter spacing (1.5) is used only for English; Malayalam and Sanskrit use 0.
2. **Counting cards keep full-size mala text.** The mala side no longer shrinks to fit. It is
   a right-aligned `Wrap` of parts that breaks only at the "·". The chants side takes only the
   width it needs (at most 55% of the card), so the mala text gets the rest. English and
   Sanskrit look the same as before (one line).
3. **Short Malayalam wording (user's choice, Amendment 2).** Malayalam now shows finished
   malas only, without the "in" part:
   - Lifetime and Session: `0 മാല`; Daily with a goal: `0/10 മാല`.
   - The same short text shows on the Malayalam home card and in History (shared keys).
   - Done by leaving `malaChantsIn` empty in `app_ml.arb`; the helper skips an empty part.

## Files

| File | Change |
|------|--------|
| `lib/screens/counting_screen.dart` | Top bar `Flexible` pill; pill text `FittedBox` and English-only letter spacing; `_FooterStat` takes mala parts, uses a `Wrap`, chants side limited to 55%. |
| `lib/core/utils/mala_text.dart` | New `malaDoneParts`; `malaDoneText` / `malaSplitText` built on it; empty "in" text is skipped. |
| `lib/l10n/app_ml.arb` | `malasDone` → `{count} മാല`, `malaGoalDone` → `{done}/{target} മാല`, `malaChantsIn` → empty. |
| `lib/l10n/app_en.arb` | `@malaChantsIn` description: an empty translation hides the part. |
| `lib/l10n/app_localizations*.dart` | Regenerated with `flutter gen-l10n`. |
| `test/core/utils/mala_text_test.dart` | Tests for `malaDoneParts` and the Malayalam wording. |
| `test/screens/counting_screen_test.dart` | `pumpCounting` takes a locale and screen size. Two new tests on a 360 x 800 Malayalam screen: the paused pill fits (this test fails on the old code with "RenderFlex overflowed by 77 pixels"), and the cards show `0 മാല` with no overflow. |
| `test/widgets/goldens/counter_card_ml.png` | Regenerated; only the Malayalam mala text changed. |

## Checks

- `flutter gen-l10n`, `dart format .`: done.
- `flutter analyze`: no issues.
- `flutter test`: all 502 tests pass.
- On a phone (dev flavor, 720 x 1600):
  - English: unchanged, paused pill and cards as before.
  - Malayalam: paused pill fits; cards show `0 മാല` / `0/10 മാല` on one line, normal and
    dimmed; home card shows `ജപങ്ങൾ · 0 മാല`.
  - Sanskrit: paused pill fits; cards fit on one line.
  - App language set back to System default afterwards. Gradle daemons stopped after each build.

## Note

The Malayalam and Sanskrit text should be read by a native reader before release.

## Security impact

None. Layout and text only.
