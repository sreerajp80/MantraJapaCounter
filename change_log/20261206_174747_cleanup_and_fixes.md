# Change log — Clean up stale files and code, and fix found issues

Implements plan: `plans/20261206_174003_cleanup_and_fixes.md` (Parts A and B).
Part C (smaller improvements) was not done; it stays listed in the plan for later.

## Part A — Stale files and code removed

Deleted (all unused by the app):
- `lib/screens/help_screen.dart` (legacy wrapper around the help hub)
- `lib/screens/settings/language_picker.dart` (`showLanguagePicker` was never called)
- `lib/widgets/goal_progress_bar.dart`, `lib/widgets/mala_count_display.dart`,
  `lib/widgets/session_list_tile.dart`
- `lib/services/counting_service.dart` and `countingServiceProvider` in
  `lib/providers/app_providers.dart` (the provider was never read)
- `test/services/counting_service_test.dart` — its 108-mala cases were moved to
  `test/core/utils/mala_test.dart` first, using `malasOf` / `chantsOf`
- `test/widgets/goal_progress_bar_golden_test.dart` and its two golden images
- `test/widget_test.dart` (placeholder test)
- `themes/` (old design hand-off zip and prototypes; still in git history)

Dead code removed:
- `JapaCounterRepository.watchCounters()` and its helper (never called; the
  stream was never closed), and the now unused `dart:async` import.
- `AppConstants.displayTimerIntervalSeconds` and `AppConstants.malaChannelName`.

Translation keys: 27 unused keys removed from `lib/l10n/app_en.arb`,
`app_ml.arb` and `app_sa.arb` (with their `@key` entries), then
`flutter gen-l10n` was run.

## Part B — Bug fixes

### B1. Undo, then app killed in the background, kept the undone counts

`lib/providers/counting_provider.dart`:
- `decrement()` now saves an undo at once, to the DB and to prefs, instead of
  batching it.
- `onPause()` writes the DB when the count *differs* from the DB
  (`!=`, was `>`).

**Change from the plan:** the plan suggested making start-up recovery trust
prefs whenever prefs and the DB differ. While coding it, this turned out to
be unsafe: the two copies are batched on different schedules (prefs every
5 taps / 5 s, DB every 20 taps / 30 s), so the DB is sometimes the newer one,
and trusting prefs could lose taps. Recovery therefore keeps its "take the
higher count" rule, and an undo is saved at once so a lower count is never
held in only one place. Same result for the user, no risk of lost taps.

Tests added in `test/providers/counting_provider_test.dart`:
- undo → background → app killed → recovery: history shows 15, not 25.
- an undo is in the DB and prefs right away, with no pause.
Both tests fail on the old code (checked) and pass now.

### B2. History day headings were always in English

- `lib/core/utils/day.dart`: new `localDayKey()` (language-free `yyyy-MM-dd`
  group key) and `formatDayHeading()` (`intl` `DateFormat.yMMMd` in the app
  language; Sanskrit falls back to English, because `intl` has no Sanskrit
  date data — the same fallback the Material widgets already use).
- `lib/repositories/japa_counter_repository.dart` groups by `localDayKey`; the
  English month list is gone from the repository.
- `lib/models/daily_summary.dart`: `date` is now documented as the group key,
  not display text.
- `lib/screens/history/history_screen.dart`: "today" is compared by day, not
  by English text; its own copy of the month list is gone.
- `lib/screens/history/history_day_group.dart` shows `formatDayHeading(...)`.
- `test/helpers/fake_japa_counter_repository.dart` uses `localDayKey`.
- `test/screens/history_screen_test.dart`: headings are now `Jan 6, 2025`
  (the standard format has no leading zero; before it was `Jan 06, 2025`).
- `test/core/utils/day_test.dart`: tests for both new helpers (en, ml, sa).

### B3. Selected import (Optical Sync / chosen counters) — explicit replace

`lib/repositories/japa_counter_repository.dart`, `importSelectedData()`: for
each chosen counter, its sessions are now deleted on purpose inside the
transaction before the received counter and sessions are written. Before,
this only happened as a hidden side effect of `INSERT OR REPLACE` plus
`ON DELETE CASCADE`. User-visible behaviour is the same as the help text
says. Doc comments fixed here and in `lib/services/export_service.dart`.

Test added in `test/repositories/japa_counter_repository_export_test.dart`
(on a database with foreign keys off, so it checks the code, not the
cascade): a phone-only session of the chosen counter is gone, the other
counter's session stays. Fails on the old code (checked), passes now.

## Docs

- `docs/architecture.md`: removed `CountingService`, `MalaCountDisplay`,
  `GoalProgressBar`, `SessionListTile`; fixed the data-flow diagram and the
  history flow (`historySummariesProvider` → `getDailySummaries()`).
- `docs/project_structure.md`: `core/utils/` now mentions day helpers.
- `CLAUDE.md`, `AGENTS.md`: Dart SDK line now matches `pubspec.yaml`
  (`^3.13.5`).

## Verification

- `dart format` — 0 files changed
- `flutter gen-l10n` — run after the ARB edits
- `flutter analyze` — No issues found
- `flutter test` — all 506 tests passed (goldens included)
- Not done: manual check on a device (Malayalam history headings; undo +
  background + force stop).

## Note

The working tree also holds earlier, not yet committed work from three other
plans (clear mala labels, Malayalam counting fit, short English mala
wording). Some files are shared (`lib/l10n/*.arb`, generated l10n files,
`lib/screens/history/history_day_group.dart`).

**Security impact:** storage only (how session rows are written on undo and
on selected import). No new permissions, no network, no new dependencies.
The backup format is unchanged (`exportVersion` 1; `backup_format_test.dart`
passes).
