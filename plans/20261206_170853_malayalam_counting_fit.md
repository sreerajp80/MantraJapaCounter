# Make the counting screen fit long Malayalam text

**Status:** completed

## What the issue is

Found during the phone check of `plans/20261206_165221_clear_mala_labels.md` (720 x 1600 phone,
app language Malayalam):

1. **Top bar overflows by 13 px when paused.** The paused pill reads
   "താൽക്കാലികം · 01:20" (`pausedWithTime`). In `_topBar` (`lib/screens/counting_screen.dart`)
   the back button (64 px), the pill and the two round buttons sit in a `Row` with
   `spaceBetween`, and none of them can shrink. The pill text also has `letterSpacing: 1.5`,
   which makes Malayalam much wider. When the total is wider than the screen, Flutter draws the
   yellow-black overflow stripe (debug) and cuts the pill (release). This bug is older than the
   mala-label change.
2. **Mala text on the counting cards becomes very small.** The new text
   "0 മാലകൾ പൂർത്തിയായി · ഈ മാലയിൽ 15" is put in a `FittedBox`, which shrinks it to about
   10 px on the Lifetime and Session cards. It fits, but it is hard to read while chanting.

English and Sanskrit are shorter and look fine today; the fix must keep them looking the same.

## The fix

### 1. Top bar: let the pill shrink instead of overflowing

- Wrap `_SessionDurationPill` in `Flexible`, with 8 px gaps on both sides, so it gets only
  the space that is left between the buttons.
- Inside the pill, put the text in a `FittedBox(fit: BoxFit.scaleDown)`. When the text is too
  wide it scales down a little (Malayalam paused: about 10 px → 9 px); otherwise it is
  unchanged.
- Use `letterSpacing: 1.5` only when the app language is English. Wide letter spacing suits
  English capitals ("PAUSED") but pulls Malayalam and Sanskrit letters apart, so it is set to
  0 there. This alone makes the Malayalam pill about 20 px narrower.

### 2. Counting cards: wrap the mala text at the "·" instead of shrinking it

- Replace the `FittedBox` on the mala side of `_FooterStat` with a right-aligned `Wrap` of two
  pieces: "0 മാലകൾ പൂർത്തിയായി" and "· ഈ മാലയിൽ 15". If both fit on one line they stay on
  one line (English and Sanskrit today). If not, the second piece moves to a second line, at
  full 14 px size. The line only breaks at the "·", never in the middle of a word.
- To get the two pieces, add `malaDoneParts(l, count, malaSize)` to
  `lib/core/utils/mala_text.dart` (returns 1 or 2 strings). `malaDoneText` keeps working by
  joining those parts with " · ", so the other screens do not change.
- The chants side ("15 ജപങ്ങൾ") keeps its `FittedBox` (it is short and only shrinks in rare
  cases like "123456/1200000 ജപങ്ങൾ").
- A card that wraps gets one line taller (about 16 px). The mala circle above sits in a space
  that already resizes, so it becomes a little smaller instead of anything overflowing.

## Files to change

| File | Change |
|------|--------|
| `lib/screens/counting_screen.dart` | `_topBar`: `Flexible` + gaps around the pill. `_SessionDurationPill`: `FittedBox` around the text, letter spacing only for English. `_FooterStat`: mala side becomes a right-aligned `Wrap` of the mala parts; takes a `List<String>` instead of a `String`. `_footer`: passes the parts. |
| `lib/core/utils/mala_text.dart` | Add `malaDoneParts`; `malaDoneText` and `malaSplitText` build on it (same output as now). |
| `test/core/utils/mala_text_test.dart` | Tests for `malaDoneParts` (1 part when no "in" part, 2 parts otherwise, empty when no mala). Existing tests stay and must still pass. |
| `test/screens/counting_screen_test.dart` | New widget tests on a narrow 360 x 800 screen in Malayalam: (a) with a paused saved session the top bar shows the pill and there is no overflow error; (b) after some taps the cards show the full mala text with no overflow error. |

No ARB change, no other screen changes.

## Steps

1. Change `mala_text.dart` and add its tests.
2. Change `counting_screen.dart`.
3. Add the two widget tests.
4. `dart format .`, `flutter analyze`, `flutter test`.
5. Build the dev flavor and check on the phone in Malayalam, English and Sanskrit: top bar while
   counting and while paused, and the three cards, in normal and dimmed mode. Set the app
   language back to System default afterwards. Stop the Gradle daemons.
6. Write the change log.

## Other options considered

- **Always put the mala text on its own line under the chants** (all languages). Simple, but
  every card gets taller in English too, for no reason.
- **Shorter Malayalam wording** (for example "0 മാല · ഈ മാലയിൽ 15"). Fewer characters, but it
  drops "പൂർത്തിയായി" (finished), which is the word the last change was about.
- **Smaller back button** in the top bar. Gains about 20 px, but the button is the main way out
  of the screen and should stay large.

## Risks

- Changing letter spacing by language changes the look of the pill slightly in Malayalam and
  Sanskrit (letters closer together). English is unchanged.
- Golden tests: no golden covers the counting screen, so none should change. If one does, I
  will stop and add an amendment.

## Security impact

None. Layout only; no permission, storage, network or dependency change.

## Note (found during the phone check)

With the `Wrap` alone, the Malayalam first part ("0 മാലകൾ പൂർത്തിയായി") still broke onto two
lines, because the card gave the chants side and the mala side a fixed half each. To reach the
result this plan describes, the chants side now takes only the width it needs (at most 55% of
the card, still shrink-to-fit), and the mala side gets the rest. Same widget (`_FooterStat`),
same file; no new files.

## Amendment 2: shorter Malayalam wording (user's choice)

On the phone the Malayalam cards still needed two lines ("0 മാലകൾ പൂർത്തിയായി · ഈ മാലയിൽ 17"),
which the user found too long. The user chose this Malayalam wording:

| Card | Before | After |
|------|--------|-------|
| Lifetime | `0 മാലകൾ പൂർത്തിയായി · ഈ മാലയിൽ 17` | `0 മാല` |
| Daily (with goal) | `0 / 10 മാലകൾ പൂർത്തിയായി` | `0/10 മാല` |
| Session | `0 മാലകൾ പൂർത്തിയായി · ഈ മാലയിൽ 17` | `0 മാല` |

The keys are shared, so the same short text also shows on the home card and in History in
Malayalam. The number is still finished malas only (15 chants → `0 മാല`). The chants in the
unfinished mala are no longer shown in Malayalam; on the counting screen the circle already says
how many beads are left ("91 മണികൾ ബാക്കി"). English and Sanskrit do not change.

Extra changes:

| File | Change |
|------|--------|
| `lib/l10n/app_ml.arb` | `malasDone` → `{count} മാല`; `malaGoalDone` → `{done}/{target} മാല`; `malaChantsIn` → empty (hides the "in" part). |
| `lib/l10n/app_en.arb` | `@malaChantsIn` description: an empty translation hides this part. |
| `lib/l10n/app_localizations*.dart` | Regenerated with `flutter gen-l10n`. |
| `lib/core/utils/mala_text.dart` | The "in" part is added only when its text is not empty. |
| `test/core/utils/mala_text_test.dart` | Malayalam tests: `0 മാല`, `0/10 മാല`, no "in" part. |
| `test/screens/counting_screen_test.dart` | Malayalam card test now expects `0 മാല` on all three cards and no "in" part. |
| `test/widgets/goldens/counter_card_ml.png` | Regenerated with `--update-goldens` (only the Malayalam mala text changes). |

Then: format, analyze, test, rebuild, check Malayalam and Sanskrit on the phone, set the
language back to System default, stop the Gradle daemons.
