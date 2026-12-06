# Clean up stale files and code, and fix found issues

**Status:** completed

## Background

A full review of the app was done on 2026-12-06. `flutter analyze` reports
0 issues, and the layer rules hold (no SQL, prefs keys or raw UI strings in
widgets; no `print`; models are pure Dart). The review found stale files and
code, two real bugs, and some smaller improvements.

Note: the working tree still has uncommitted work from three earlier plans
(clear mala labels, Malayalam counting fit, short English mala wording). That
work should be committed first, so this cleanup is a separate, easy-to-review
commit.

The work is split in three parts. Each part can be approved on its own.

---

## Part A — Remove stale files and code

### A1. Unused Dart files (nothing in `lib/` imports them)

| File | Why it is stale |
|------|-----------------|
| `lib/screens/help_screen.dart` | "Legacy" wrapper around `HelpHomeScreen`; the router uses the help hub directly. |
| `lib/screens/settings/language_picker.dart` | `showLanguagePicker` is never called; the language screen replaced it. |
| `lib/widgets/goal_progress_bar.dart` | Not used by any screen (only by its own golden test). |
| `lib/widgets/mala_count_display.dart` | Not used anywhere. |
| `lib/widgets/session_list_tile.dart` | Not used anywhere; history uses `history_session_row.dart`. |
| `lib/services/counting_service.dart` | `countingServiceProvider` is never read. All counting logic lives in `CountingNotifier`. It also holds a broken fake UUID helper. |

Also remove:
- `countingServiceProvider` and its import in `lib/providers/app_providers.dart`.
- `test/services/counting_service_test.dart` (it only tests thin wrappers
  around `malasOf` / `chantsOf`, which `test/core/utils/mala_test.dart`
  already covers — check this before deleting, and move any missing case).
- `test/widgets/goal_progress_bar_golden_test.dart` and its two goldens
  `test/widgets/goldens/goal_progress_bar_complete.png`,
  `test/widgets/goldens/goal_progress_bar_progress.png`.
- `test/widget_test.dart` — a placeholder `expect(true, isTrue)` test.

### A2. Unused code inside kept files

- `lib/repositories/japa_counter_repository.dart`: `watchCounters()` and
  `_refreshCounterStream()` — never called, and the stream controller is never
  closed (a leak if anyone did call it).
- `lib/core/constants/app_constants.dart`: `displayTimerIntervalSeconds` and
  `malaChannelName` are never used. (`malaChannelId` stays — it is used to
  delete the old mala channel.)

### A3. Unused translation keys (27 keys, in all three ARB files)

`labelMala`, `aboutMadeWithPrefix`, `aboutMadeWithSuffix`, `aboutAuthor`,
`aboutAuthorValue`, `aboutEmail`, `aboutLicense`, `aboutLicenseValue`,
`aboutAiUsed`, `aboutAiUsedValue`, `aboutIdeUsed`, `aboutIdeUsedValue`,
`sectionLanguage`, `malaSoundSub`, `sectionPracticeGuide`,
`sectionPracticeGuideSub`, `howItWorks`, `howItWorksSub`, `helpCountingTitle`,
`helpCountingBody`, `helpUndoTitle`, `helpUndoBody`, `helpTimerTitle`,
`helpTimerBody`, `helpResetTitle`, `helpResetBody`, `settingsLanguageSub`.

Remove each key and its `@key` entry from `lib/l10n/app_en.arb`,
`lib/l10n/app_ml.arb`, `lib/l10n/app_sa.arb`, then run `flutter gen-l10n`.
(The About values come from `assets/config/app_config.json`, so the
`about*` keys are left over from before that change.)

### A4. Old design hand-off folder

- `themes/` (1.7 MB): `Mobile app screen 1-handoff.zip` and its extracted
  HTML/JSX prototypes. The design is already built into the app. Delete the
  folder from git. (It stays in git history if ever needed.)

### A5. Docs that point at removed code

- `docs/architecture.md`: remove `CountingService`, `MalaCountDisplay`,
  `GoalProgressBar`, `SessionListTile` from the lists; fix the data-flow line
  to `Widget → CountingNotifier → JapaCounterRepository / SettingsRepository`.
- `docs/project_structure.md`: check the tree matches after the removals.
- `CLAUDE.md`: Dart SDK line says `^3.13.0`; `pubspec.yaml` says `^3.13.5`.
  Make the doc match pubspec.

Docs kept on purpose: `implementation_plan.md`, `implementation_progress.md`,
`workflow_rules.md`, `project_structure.md` are part of the mandatory
baseline docs (`docs/guidelines/DOCS_FOLDER_GUIDELINE.md` §6).
`docs/improvements.md` is a roadmap of ideas, so it stays.

---

## Part B — Bug fixes

### B1. Undo, then app goes to background, then app is killed → history keeps the undone counts

Where: `lib/providers/counting_provider.dart`, `onPause()`.

`onPause()` writes the DB only when `session.tapCount > _lastDbWrittenCount`.
After an undo, `tapCount` is *lower* than what the DB holds, so nothing is
written, and `_stopTimers()` also cancels the pending debounce write. If
Android then kills the app, recovery in `init()` also only updates the DB when
prefs is *higher* (`rowCount > existing.count`), so the extra counts stay in
history for good.

Example: DB written at 20 → user taps to 25 → undoes to 15 → switches app →
app is killed. History shows 20, not 15.

Fix:
- In `onPause()`, write the DB when `session.tapCount != _lastDbWrittenCount`.
- In `init()` recovery, trust prefs when it differs from the DB row
  (`rowCount != existing.count`), since prefs is written more often than the
  DB. Think carefully here: the "never lose taps" rule must still hold. Prefs
  is always written at the same moment or later than the DB (first tap writes
  both; prefs batches every 5 taps / 5 s, DB every 20 taps / 30 s; exit and
  pause write both), so prefs is the newer copy.
- Add tests in `test/providers/counting_provider_test.dart` for both paths.

> **Implementation note:** the recovery change above was not done. Prefs is
> *not* always the newer copy (the two batch schedules do not line up), so
> trusting prefs could lose taps. Instead, an undo is now saved to both
> places at once, and recovery keeps "take the higher count". See the
> change log `change_log/20261206_174747_cleanup_and_fixes.md`.

### B2. History day headers are always in English

Where: `lib/repositories/japa_counter_repository.dart` (`_formatDate`),
`lib/models/daily_summary.dart`, `lib/screens/history/history_screen.dart`
(its own `_formatDate`), `lib/screens/history/history_day_group.dart`.

The repository builds the day label with a hard-coded English month list
("Dec 05, 2026"), and the screen shows it as is. In Malayalam or Sanskrit the
history day headers still show English month names. This also puts UI text in
the repository layer.

Fix:
- Add a `DateTime day` field (local midnight) to `DailySummary`. Keep `date`
  only as the grouping key, or replace it with a `yyyy-MM-dd` key.
- Format the label in the widget with `intl` `DateFormat.yMMMd(locale)`.
- Compare "today" by day, not by English string.
- Update history tests (and `test/helpers/fake_japa_counter_repository.dart`).

### B3. Selected import (Optical Sync) wipes a counter's history by a hidden side effect

Where: `lib/repositories/japa_counter_repository.dart`, `importSelectedData()`.

The code comment says "no existing data is deleted". But the counter is
written with `INSERT OR REPLACE`, and with `PRAGMA foreign_keys = ON` plus
`ON DELETE CASCADE`, SQLite deletes the old counter row *and all its sessions*
before inserting the new one. (Checked with SQLite 3.53: REPLACE of a parent
row removed both child rows.) The help text says an existing counter "is
replaced by the received copy", so the result matches the help, but only by
accident.

Fix: make it explicit and safe:
- Inside the transaction, for each chosen counter, first delete its sessions
  (`DELETE FROM japa_sessions WHERE counterId = ?`), then upsert the counter
  with `ConflictAlgorithm.replace`, then insert the received sessions.
- Fix the doc comments in the repository and `export_service.dart`
  ("chosen counters are replaced, other counters are not touched").
- Add a test that a local-only session of a replaced counter is gone and a
  session of an untouched counter stays.

---

## Part C — Smaller improvements (suggested, can be done later)

1. **Notification channels reset on every start.**
   `NotificationService.init()` deletes and re-creates the daily-goal channel
   each launch. This throws away any change the user made to that channel in
   Android settings (for example turning sound on or importance down). Do the
   delete only once, with a stored "channel version" in prefs.
2. **Timer leak guard.** `CountingNotifier._startTimers()` does not cancel old
   periodic timers first. If `onResume()` runs twice without `onPause()`, two
   sets of timers run. Cancel before starting.
3. **Pulling down the notification shade ends the Meru pause.** The screen
   calls `onPause()` on `AppLifecycleState.inactive` too. Consider ending the
   Meru pause only on `paused`, while still flushing writes on `inactive`.
4. **Clock use is mixed.** `CountingNotifier` uses `countingClockProvider` in
   some places and `DateTime.now()` in others. Use the provider everywhere so
   day-change tests are reliable.
5. **Riverpod legacy API.** `CountingNotifier` and `SettingsNotifier` use
   `StateNotifier` from `flutter_riverpod/legacy.dart`. Plan a move to
   `Notifier` / `AsyncNotifier` (Riverpod 3) before the legacy API is removed.
6. **Big files.** `lib/screens/counting_screen.dart` (1228 lines) and
   `counting_provider.dart` (1044 lines) are hard to read. Split the screen
   into widgets under `lib/screens/counting/`, and move the write-batching
   helpers out of the notifier.
7. **`intl: any`** in `pubspec.yaml` — pin to the version `flutter_localizations`
   needs, so a resolver change cannot surprise a build.

Part C is listed for your choice. This plan implements only Parts A and B
unless you say otherwise.

---

## Files to change (Parts A and B)

Delete:
- `lib/screens/help_screen.dart`
- `lib/screens/settings/language_picker.dart`
- `lib/widgets/goal_progress_bar.dart`
- `lib/widgets/mala_count_display.dart`
- `lib/widgets/session_list_tile.dart`
- `lib/services/counting_service.dart`
- `test/services/counting_service_test.dart`
- `test/widgets/goal_progress_bar_golden_test.dart`
- `test/widgets/goldens/goal_progress_bar_complete.png`
- `test/widgets/goldens/goal_progress_bar_progress.png`
- `test/widget_test.dart`
- `themes/` (whole folder)

Edit:
- `lib/providers/app_providers.dart`
- `lib/providers/counting_provider.dart`
- `lib/repositories/japa_counter_repository.dart`
- `lib/services/export_service.dart` (comments only)
- `lib/core/constants/app_constants.dart`
- `lib/models/daily_summary.dart`
- `lib/screens/history/history_screen.dart`
- `lib/screens/history/history_day_group.dart`
- `lib/l10n/app_en.arb`, `lib/l10n/app_ml.arb`, `lib/l10n/app_sa.arb`
  (+ regenerated `lib/l10n/app_localizations*.dart`)
- `test/providers/counting_provider_test.dart`
- `test/providers/history_provider_test.dart` / `test/screens/history_screen_test.dart`
- `test/repositories/` (new selected-import test)
- `test/helpers/fake_japa_counter_repository.dart`
- `docs/architecture.md`, `docs/project_structure.md`, `CLAUDE.md`

**Security impact:** storage only. B1 and B3 change how session rows are
written and how selected import replaces a counter; no new permissions, no
network, no new dependencies. The backup JSON format does not change
(`exportVersion` 1 stays; `backup_format_test.dart` must still pass).

## Verification

- `dart format .`
- `flutter gen-l10n` (after ARB edits)
- `flutter analyze` → 0 issues
- `flutter test` → all pass (golden tests included)
- Manual check on the dev flavor: Malayalam history headers show Malayalam
  months; undo + background + force stop keeps the right count.
