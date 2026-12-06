# Change log: Clear mala and unit labels ("0 malas done · 15 in")

Implements plan: `plans/20261206_165221_clear_mala_labels.md` (including its amendment)

## What changed

Mala numbers now count **finished** malas only. Before, every screen rounded up, so 15 chants
showed "1 mala", which read as "1 mala done". Now 15 chants shows "0 malas done · 15 in", and
123 chants shows "1 mala done · 15 in". This now matches the Help text ("115 counts = 1 mala
and 7 counts").

- With a goal, the line reads "0 / 10 malas done". The target side still rounds up, so a goal
  of 1,000 chants still asks for 10 malas.
- The counting screen cards no longer show the hard-coded `c` and `m`. They say "15 chants" and
  "0 malas done · 15 in", from the ARB files in all three languages.
- History durations are written out ("45 s", "1 min", "1 h 5 min") instead of "45s", "1m",
  "1h 5m", so "m" can no longer be read as mala.
- The home header "MALAS" stat and the About counter "Malas" ring count finished malas.

## Files

| File | Change |
|------|--------|
| `lib/core/utils/mala_text.dart` (new) | `malaDoneText`, `malaSplitText`, `malaGoalText`, `durationText`: one place that builds these labels for every screen. |
| `lib/core/utils/mala.dart` | Doc comment only: `malaForCount` (rounds up) is now for goal targets only. |
| `lib/widgets/counter_card.dart` | Big line, today line and lifetime line use the new labels. |
| `lib/screens/counting_screen.dart` | Footer cards: "chants" word from ARB, full mala text, shrink-to-fit (`FittedBox`) so long text never overflows. |
| `lib/providers/counter_stats_provider.dart` | `totalMalas`, `todayMalas` and the home header total use `malasOf` (finished malas). |
| `lib/screens/about_counter_screen.dart` | "Malas" ring uses `malasOf`; goal target unchanged. |
| `lib/screens/history/history_day_group.dart` | Mala text and duration use the new labels; the stats line is a `Wrap`, so a long line moves to a second row instead of overflowing. |
| `lib/screens/history/history_session_row.dart` | Mala part uses the stored split with the new wording; duration uses `durationText`; up to 2 lines. |
| `lib/l10n/app_en.arb`, `app_ml.arb`, `app_sa.arb` | Added `malasDone`, `malaChantsIn`, `malaGoalDone`, `unitChants`, `durationMinutes`, `durationHoursMinutes`. Removed the now-unused `cardChantsMala`, `cardMala`, `cardMalaProgress`, `malaCount`. |
| `lib/l10n/app_localizations*.dart` (4 files) | Regenerated with `flutter gen-l10n`. |
| `test/core/utils/mala_text_test.dart` (new) | 14 tests: 0, 15, 108, 123 chants, custom mala size, no mala, negative input, stored split, goals (incl. round-up target), durations. |
| `test/widgets/goldens/counter_card_*.png` (4 files) | (Amendment) Regenerated with `--update-goldens`; only the mala text differs. |

Not changed: database, backup format, import, stored session `malas` / `chants` (already
finished malas), mala sound, goals and the counting circle.

## Checks

- `flutter gen-l10n`, `dart format .`: done.
- `flutter analyze`: no issues.
- `flutter test`: all 495 tests pass (includes translation parity and the refreshed goldens).
- On a phone (dev flavor, 720 x 1600): home card, home header, counting cards (normal and
  dimmed) and History all show the new text, in English. In Malayalam the home card wraps
  neatly to two lines. Gradle daemons were stopped after the build.

## Found during the phone check (not fixed here)

1. **Malayalam counting cards:** the mala text fits, but `FittedBox` shrinks it to about 10 px
   on the Lifetime and Session cards. Readable, but small. A follow-up could give the mala text
   its own line on these cards, or use shorter Malayalam wording.
2. **Already there before this change:** in Malayalam, the paused pill in the counting screen's
   top bar ("താൽക്കാലികം · 01:20") overflows by 13 px (yellow-black stripe in debug builds).
   This change does not touch the top bar.

## Note

The Malayalam and Sanskrit text should be read by a native reader before release. Existing
users will see some mala numbers drop by one (e.g. 15 chants: 1 → 0); this is the intended fix.

## Security impact

None. Text and display only.
