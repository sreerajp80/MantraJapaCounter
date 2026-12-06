# Architecture — Mantra Japa Counter

This document defines the architectural design, layer boundaries, state management, and persistence patterns for the Mantra Japa Counter application.

Read [AGENTS.md](../AGENTS.md) and [CLAUDE.md](../CLAUDE.md) before making any code modifications. See [GUIDELINES_MANIFEST.md](GUIDELINES_MANIFEST.md) for the complete list of guidelines.

---

## 1. Scope

- Product: `Mantra Japa Counter`
- Repository type: `application`
- Engineering standard profiles in force:
  - `Core Baseline`
  - `Production App Extension`
- Platforms: `Android`

---

## 2. Goals And Non-Goals

### Goals

- Allow users to create and manage multiple named mantra counters independently.
- Count mantra repetitions (japa) with a simple tap interface, including configurable increment steps and automatic mala tracking (108 counts per mala by default, set per counter, or no mala at all).
- Persist all session history with duration and count data, grouped by date for easy review.
- Support daily and lifetime goal setting with visual progress indicators per counter.
- Provide JSON-based import/export for data backup and restore. Backups from any earlier version of the app always import.
- Deliver a fully offline, battery-efficient experience with zero data loss even after unexpected app termination.

### Non-Goals

- No cloud sync or online backup.
- No social sharing or community features.
- No multi-device or multi-account support.
- No web or desktop platform support in this release.
- No audio playback of mantras; notifications use vibration and device sounds only.

---

## 3. Architecture Summary

> The app uses a Tier 1 layer-first Flutter structure with Riverpod for state management.
> Screens delegate all business logic to use-case services; local persistence is isolated behind
> repository abstractions over a sqflite database. Session crash-recovery state is additionally
> written to SharedPreferences on every tap batch, keeping the zero-data-loss guarantee. App-wide configuration is injected at startup through a Riverpod
> ProviderScope at the root widget tree. The app is fully offline; no network access is used
> or permitted.

---

## 4. Repository Structure

### Current Structure Tier

- `Tier 1` (Layer-First)
- Why this tier is appropriate:
  - Single product domain: tracking mantra repetitions across multiple named counters.
  - Maintained by a single developer; no parallel team feature branches.
  - Six screens sharing a common data model; feature-first partitioning adds overhead without benefit.

### Top-Level Source Layout

```text
lib/
|-- core/
|   |-- config/       # AppConfig + ConfigService (About screen). Fixed path.
|   |-- constants/    # AppConstants: timing, limits, prefs keys, mala size
|   |-- flavor/       # AppFlavorConfig (dev / prod)
|   |-- locale/       # LocaleConfig: device locale -> en / ml / sa
|   |-- logging/      # AppLogger (engineering standard §14)
|   |-- routing/      # go_router route definitions
|   `-- utils/        # Mala maths + generated build metadata (*.g.dart)
|-- l10n/             # ARB files + generated AppLocalizations
|-- models/           # Immutable domain models: Counter, JapaSession, CounterStatus, DailySummary, ActiveSession
|-- providers/        # Riverpod providers: counters list, active session, history, settings
|-- repositories/     # Data access: JapaCounterRepository (sqflite), SettingsRepository (shared_preferences)
|-- screens/          # One file per simple screen: counting, about_counter, about, appearance, features, optical_sync
|   |-- counter_list/ # Home screen + its header, list item, options sheet, counter dialog, import/export dialog
|   |-- history/      # History screen + its hero, day group, session row
|   |-- settings/     # Settings screen + its tiles, brightness row, info cards, notification sound picker
|   `-- help/         # Help home + one screen per help topic
|-- services/         # Platform services: ExportService, EncryptionService, OpticalSyncService, QrDecoderService, ScreenService, SoundService, NotificationService, SessionRecoveryService
|-- theme/            # Colors, text styles, ThemeData
|-- widgets/          # Shared reusable widgets: CounterCard, CircularProgressWidget, TempleMalaCircle, etc.
`-- main.dart
```

### Ownership Rules

| Path | Responsibility |
|------|----------------|
| `lib/core/config/` | `AppConfig` + `ConfigService` for the About screen only |
| `lib/core/constants/` | App-wide technical constants (values only) |
| `lib/core/flavor/` | Build flavor detection |
| `lib/core/locale/` | Locale policy (which device languages map to which app language) |
| `lib/core/logging/` | `AppLogger` — the only logger; no `print` / `debugPrint` |
| `lib/core/routing/` | go_router route definitions |
| `lib/core/utils/` | Small pure helpers (mala maths) and generated build metadata |
| `lib/theme/` | Theme tokens, text styles, `ThemeData` |
| `lib/models/` | Immutable domain entities; no Flutter imports, no sqflite imports |
| `lib/providers/` | Riverpod providers bridging services/repositories to UI; no direct sqflite access |
| `lib/repositories/` | sqflite + SharedPreferences access; maps DB rows to domain models; no business logic |
| `lib/screens/` | Build UI from widgets; read providers; initiate navigation; no direct DB or service calls |
| `lib/services/` | Business logic; calls repositories; no navigation, no widget imports, no UI copy strings |
| `lib/widgets/` | Reusable Flutter widgets; accept display data only; no business logic |

---

## 5. App Initialization Sequence

| Step | Code / Call | Notes |
|------|-------------|-------|
| 1 | `WidgetsFlutterBinding.ensureInitialized()` | Always first |
| 2 | `SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp])` | Lock portrait before any frames render |
| 3 | `openDatabase(path, version: AppConstants.dbVersion, onCreate: ..., onUpgrade: ...)` | Apply the current schema version (5); runs migrations 1→2→3→4→5 if upgrading |
| 4 | `SharedPreferences.getInstance()` | Used for crash-recovery active session and user settings |
| 5 | `AppFlavorConfig.init(flavor)` | Read flavor via `String.fromEnvironment('FLUTTER_APP_FLAVOR')` — auto-populated by `--flavor` |
| 6 | `FlutterLocalNotificationsPlugin.initialize(...)` | Create Android notification channels for goal and mala alerts |
| 7 | `SessionRecoveryService.recoverIfNeeded(db, prefs)` | Write any abandoned in-progress session from SharedPreferences to DB |
| 8 | `runApp(ProviderScope(child: MantraJapaCounterApp()))` | Riverpod scope wraps the full app |

Session recovery (step 7) restores any active session that was abandoned due to process kill or
crash, writing it to the database before the UI mounts. This keeps the zero-data-loss
guarantee.

---

## 6. App Lifecycle Behavior

| Lifecycle State | App Behavior |
|----------------|--------------|
| `resumed` | Resume the counting timer if a session is active; re-register notification listeners if needed |
| `inactive` | Flush pending SharedPreferences batch for active session immediately (handles incoming calls, notification shade) |
| `hidden` | No extra work; on Android it comes just before `paused`, which does the writes |
| `paused` | Write current active session state to SharedPreferences; flush pending batched DB write |
| `detached` | Perform final session DB write; close any open export file handles |
| Memory pressure | Clear cached gradient objects; do not clear session state or provider state |

---

## 7. Offline Behavior

- **Connectivity requirement**: fully offline
- **Network permission**: `INTERNET permission absent` from the merged release manifest
- **Offline data source**: sqflite (counters and sessions), SharedPreferences (active session crash recovery, user settings)

The merged Android release manifest MUST NOT contain `<uses-permission android:name="android.permission.INTERNET" />`.
Verify before every release:

```bash
aapt2 dump permissions build/app/outputs/flutter-apk/app-arm64-v8a-prod-release.apk | grep -i internet
```

Expected output: no lines. Or open the merged manifest under `build/app/intermediates/` (a
`merged_manifest*` folder for the `prodRelease` variant; the exact folder name differs between AGP
versions) and search for `INTERNET`. All dependencies must be audited for transitive network
activity before each release.

`AndroidManifest.xml` removes `INTERNET` and `ACCESS_NETWORK_STATE` with `tools:node="remove"` as a
safety net. Optical Sync receive reads QR codes with the `camera` plugin (live YUV frames) and
ZXing core on the Android side (`QrFrameDecoder.kt`, channel
`com.sreerajp.mantrajapacounter/qr_decoder`, wrapped by `QrDecoderService`). Google ML Kit is not
used, because it brings Google's `datatransport` usage-log uploader and the `INTERNET` permission.
Only the rows under the on-screen guide box are sent to the decoder, with a crop rectangle.
While sending, `ScreenService` (channel `com.sreerajp.mantrajapacounter/screen`) keeps the
screen on at the normal brightness. The send screen's slider calls `setSendBrightness` to go from
the normal level (read with `getCurrentBrightness`) up to full; the boost is dropped when sending
stops or the app goes to the background, so the user's brightness setting always comes back.
Both Optical Sync providers are auto-dispose, so each visit to the screen starts fresh.

`ScreenService.setAppBrightness` also applies the user's screen brightness setting (Settings →
Display). `SettingsNotifier` calls it at app start and each time the setting changes. Only this
app's window brightness changes (no permission needed; the system level is untouched). `-1`
follows the system; custom levels have a small floor on the Android side so the screen never goes
fully black.

---

## 8. State Management

- Primary pattern: Riverpod (StateNotifier + AsyncNotifier + StreamProvider)
- Why Riverpod:
  - Compile-safe provider references without requiring BuildContext in service or logic layers.
  - `StreamProvider` wraps sqflite reactive queries so screens see the latest database state.
  - Clean test overrides via `ProviderContainer(overrides: [...])` without widget tree overhead.
- State boundaries:
  - Widgets own: animation controllers, focus nodes, scroll position, local form state
  - Providers own: counter list, active session tap count and timer state, history list, settings values
  - Services own: counting business logic, mala calculation, session batching thresholds, notification triggers

---

## 9. Data Flow

```text
Widget (tap) → CountingNotifier (provider) → JapaCounterRepository → sqflite (batch: every 20 taps or 30s)
                         ↓
                  SettingsRepository → SharedPreferences (crash-recovery batch: every 5 taps or 5s)
```

Additional flows:

- `HistoryScreen` → `historySummariesProvider` (FutureProvider) → `JapaCounterRepository.getDailySummaries()` → sqflite
- `SettingsScreen` → `settingsProvider` → `SettingsRepository` → SharedPreferences

Intentional layer omissions:

- `AboutScreen` reads static content; no provider or repository involved.
- `SettingsRepository` writes directly to SharedPreferences without a service layer; no business logic is needed for simple key-value preferences.

### Rules

- Widgets must not know: SQL, SharedPreferences keys, file paths, notification channel IDs.
- Services must not know: navigation routes, widget lifecycle, or UI copy strings.
- Repositories abstract: sqflite table names, column names, SharedPreferences keys, file system paths.

---

## 10. Error Handling Architecture

- **Global error handler**: `FlutterError.onError` and `PlatformDispatcher.instance.onError` configured in `main()`.
- **Domain exception hierarchy**: `AppException` sealed class in `lib/core/errors/app_exception.dart`.

| Exception Class | Thrown By | Meaning |
|----------------|-----------|---------|
| `StorageException` | JapaCounterRepository | sqflite read or write failure |
| `ValidationException` | ExportService | Import JSON failed schema validation |
| `ImportParseException` | ExportService | JSON malformed or unexpected top-level structure |
| `EncryptedExportException` | ExportService | Import JSON is encrypted with AES-256-GCM and requires passphrase decryption |

- **Error escalation policy**: transient DB write errors during counting are retried once silently; persistent failures show a SnackBar; session data is never silently discarded (SharedPreferences copy always available for recovery).
- **Fatal error screen**: if the database cannot be opened on startup, show a simple error screen with a "clear app data and restart" option.

---

## 11. Domain Model

### Current Schema Version

SQLite schema version: `5` (migrations v1 → v5 are tested)

Migration history:

| Version | Change Summary |
|---------|---------------|
| 1 | Initial schema: `counters` table (id TEXT PK, name, initialCount, incrementStep, goal, dailyGoal, startDate, createdAt, status TEXT) |
| 2 | Added `japa_sessions` table (id TEXT PK, counterId TEXT FK CASCADE, counterName, count INTEGER, timestamp INTEGER, duration INTEGER); added indices on counterId and timestamp |
| 3 | Added `malas` INTEGER, `chants` INTEGER columns to `japa_sessions`; added `disabledAt` INTEGER, `disabledReason` TEXT columns to `counters` |
| 4 | Added `isLocked` INTEGER (default 0) to `counters` |
| 5 | Added `malaSize` INTEGER (default 108) to `counters` — counts per mala; 0 = no mala count |

### Core Models Or Entities

| Type | Purpose | Mutable? | Notes |
|------|---------|----------|-------|
| `Counter` | Named mantra practice configuration with count, goals, mala count, and lifecycle status | No | Immutable; state changes produce new instances via `copyWith`. `malaSize` defaults to 108; 0 means no mala count. JSON writes `malaSize` only when it is not 108, so default counters export the same as before this field existed |
| `JapaSession` | Single completed counting session (count, malas, chants, timestamp, duration) | No | Append-only; never edited after creation |
| `CounterStatus` | Enum: ACTIVE, DISABLED_SUCCESS, DISABLED_FAILURE | No | Controls counter visibility in the active list |
| `DailySummary` | Sessions grouped by date with aggregated totals | No | Computed at read time; not stored in DB |
| `ActiveSession` | In-progress session state during counting | Yes | Held in `CountingNotifier`; serialized to SharedPreferences for crash recovery. `carriedCount` / `carriedDurationMs` hold the part of an unfinished mala already stored in earlier-day rows (see below). `malaSize` is copied from the counter when the session starts and kept for the whole session |

### Unfinished Mala Across Days

- When the user leaves mid-mala, the session is paused and resumes next time, even on a later day.
- Taps are stored on the day they are made. On the first tap of a new day (or when counting goes
  past midnight), `CountingNotifier` closes the current `japa_sessions` row with its own day's taps
  and starts a new row dated today. `ActiveSession.tapCount` stays the whole-session total (it drives
  the mala ring and the mala checks); the row stores `tapCount - carriedCount`.
- Undo cannot go below `carriedCount` — taps stored on an earlier day are not undone.
- The counting screen shows a non-blocking "Unfinished mala from an earlier day" banner with a
  **Start new** button, and the menu has **Finish & start new**. Both call
  `CountingNotifier.finishAndStartNew()`, which keeps the counts made so far and starts a fresh
  session at 0 (unlike **Reset session**, which deletes the current session's counts).
- The banner shows when a visit opens on a mala that still holds earlier-day taps (also after
  leaving and coming back the same day). Once shown, it stays for the rest of the visit, even after
  the mala is complete — then its text changes to "This session started on an earlier day". It goes
  away when a new session is started; on the next visit it shows only if the mala in progress still
  holds earlier-day taps.
- No schema change and no export format change: each day's part is a normal session row.

### Per-Counter Mala Count

- Each counter has a mala count (`Counter.malaSize`, default 108). It is set in the Add / Edit
  counter dialog. It must be at least 1, at least the increment step, and not more than the daily
  or lifetime goal when those are set. The **No mala count** switch saves 0.
- Mala math lives in `core/utils/mala.dart` (`malaForCount`, `malasOf`, `chantsOf`). With no mala
  count, malas are 0 and all counts are chants.
- The counting-screen ring always has 108 beads (`AppConstants.ringBeads`). `malaRingFill` picks
  the mode:
  - **Dots** when the mala count divides 108 (each count fills `108 / malaSize` beads) or is a
    multiple of 108 (every `malaSize / 108` counts fill one bead).
  - **Percentage arc** for any other mala count (for example 5, 100, 360).
  - With no mala count, `noMalaRingFill` shows today's count against the daily goal, else the
    lifetime count against the lifetime goal, else an empty ring.
- With no mala count there is no mala sound / vibration, no Meru pause, no mala text, and no
  unfinished mala: leaving the counting screen always finishes the session.
- **Meru pause mode** (`MeruPauseMode` in `models/`, saved as `meru_pause_mode`, default `time`):
  - `time`: `CountingNotifier` starts a timer of `meruPauseSeconds` (3 / 5 / 10) that calls
    `endMeruPause()`.
  - `taps`: no timer. `CountingState.meruPauseTapsLeft` starts at `meruPauseTaps` (any value
    1–19, default 2, saved as `meru_pause_taps`; out-of-range values fall back to 2). Each tap
    in the pause is not counted and lowers it by one; the last pause tap ends the pause, so the
    next tap counts. The settings screen sets the number with a − / + stepper.
  - In both modes undo and leaving the screen end the pause at once.
- **Tap vibration** (Settings → Sound & Haptics → *Vibrate on each tap*, saved as
  `tapVibrationEnabled`, off by default): `CountingNotifier.tap()` calls
  `HapticFeedbackService.tapPulse(strength:)` only for a counted tap, not during the Meru
  pause. It is separate from the main Vibration switch (mala / goal / undo). The setting
  shows a battery warning, because a pulse on every tap adds up in long sessions.
- **Tap and undo pulses** are always sent by the app (native `vibrateTap` / `vibrateUndo`, with
  `USAGE_ALARM` like the mala and goal vibrations), never by the system haptics. On Android 11+
  phones that support `PRIMITIVE_CLICK` they are a tuned click (undo = two clicks, 70 ms apart)
  scaled by the strength; otherwise a plain pulse (tap 35 ms, undo 60 ms). The undo swipe in
  `counting_screen.dart` calls `HapticFeedbackService.undoPulse(...)`.
- **Phone vibration limits:** silent mode, DND and the phone's touch vibration setting do not
  stop these vibrations, but the phone's own vibration settings still apply: the main vibration
  switch turns all of them off, and the Alarm vibration level (Android 13+) sets the maximum
  strength. Android gives apps no reliable way to read these settings. So turning on Vibration or
  Vibrate on each tap plays one test vibration and asks "Did you feel a vibration?"
  (`vibration_test_dialog.dart`). On No, it explains the phone setting and offers
  *Open phone settings* (native `openPhoneVibrationSettings` → `ACTION_SOUND_SETTINGS`, falling
  back to `ACTION_SETTINGS`). The app setting stays on either way.
- **Sound volume / vibration strength** (Settings → Sound & Haptics → Levels, saved as
  `feedback_volume_percent` / `vibration_strength_percent`, 10–100, default 100; bad saved
  values fall back to 100). Callers pass them to the services as 0.1–1.0 (`volume:` /
  `strength:`); the services never read settings. Native code sets `STREAM_ALARM` to
  `volume × max` (at least 1) instead of max, and uses amplitude `strength × 255`. Mala and goal
  sounds still play in silent / DND mode at any level. The strength slider is hidden when
  `hasAmplitudeControl` is false, and its note says the phone's own vibration settings set the
  maximum. Letting go of a slider plays one sample (mala sound / mala
  vibration). Previews in the sound pickers use the same volume.
- If the mala count is edited while a session is paused, the session uses the new mala count when
  it is resumed (prefs and its DB row's malas / chants split are updated). Finished history rows
  keep their old split.
- The history screen uses the counter's mala count when filtered to one counter; the unfiltered
  view (many counters) uses the default of 108 for its per-day mala figure.
| `ExportData` | Top-level wrapper for JSON import/export: counters + sessions, plus optional `settings` (`BackupSettings`) and `activeSessions` (running counts, saved paused) | No | Must stay readable by every later app version; fields are never renamed or removed. Older files have no `settings` / `activeSessions` |
| `BackupSettings` | The user settings inside a backup; every field optional (null = keep the phone value). Device-only values (custom sound links, permission flag) are never included | No | Read with strict types; a wrong type refuses the whole file |

### Serialization Strategy

- JSON models: yes — `ExportData`, `Counter`, and `JapaSession` implement `toJson`/`fromJson`
- Database models: yes — each entity implements `toMap`/`fromMap` for sqflite row mapping
- Separate domain entities from transport models: no — models serve as both DB entities and JSON transport (Tier 1; shapes are identical)

### Database Indexes

| Table | Indexed Columns | Reason |
|-------|----------------|--------|
| `japa_sessions` | `counterId` | Fast lookup of all sessions for a given counter (history screen, statistics) |
| `japa_sessions` | `timestamp` | Date-range queries for daily summaries and history grouped-by-date view |

---

## 12. Dependency Management And Injection

- DI approach: Riverpod provider tree — providers defined globally in `lib/providers/`
- App-root dependencies (initialized in `main()`, injected via provider overrides):
  - `Database` (sqflite) — opened once at startup; injected into `JapaCounterRepository`
  - `SharedPreferences` — injected into `SettingsRepository` and `SessionRecoveryService`
  - `FlutterLocalNotificationsPlugin` — initialized once; injected into `NotificationService`
- Test replacement strategy:
  - Override providers in tests via `ProviderContainer(overrides: [...])` with in-memory sqflite instances
  - Use a fake `NotificationService` implementation that records calls without invoking platform channels

---

## 13. Navigation

- Navigation approach: `go_router`
- Route definition location: `lib/core/routing/router.dart`
- Protected-route strategy: none — app contains no sensitive data requiring an access lock
- Deep-link support: no

### Route Table

| Route | Screen | Notes |
|-------|--------|-------|
| `/` | CounterListScreen | Home screen; lists all active counters |
| `/counting/:counterId` | CountingScreen | Active counting session for a specific counter |
| `/history` | HistoryScreen | Full session history grouped by date |
| `/history/:counterId` | HistoryScreen (filtered) | Sessions filtered to a specific counter |
| `/counter/:counterId` | AboutCounterScreen | Statistics and details for a specific counter |
| `/settings` | SettingsScreen | Notification preferences, screen brightness, data management |
| `/about` | AboutScreen | App information and credits |

---

## 14. Persistence And External Systems

### Local Storage

- Database: `sqflite` — main data store for all counters and sessions; schema version 5
- WAL mode: enabled (`PRAGMA journal_mode=WAL`) for concurrent read performance during active counting
- Key-value storage: `shared_preferences` — active session crash recovery, notification preferences, screen brightness setting
- Secure storage: not applicable — app data contains only spiritual practice counts; no sensitive data requiring encryption

### Network

- Network client: none
- Offline behavior: fully offline

### Platform Channels Or Native Integrations

- `flutter_local_notifications`: vibration and sound notifications for daily goal achievement and mala (108-bead round) completion; custom notification channels on Android
- `file_picker`: user-selected audio file for custom notification tone (Android 13+: READ_MEDIA_AUDIO; Android ≤12: READ_EXTERNAL_STORAGE)
- `path_provider` + `share_plus`: export JSON backup to device file system or share sheet

---

## 15. Environment And Build Model

- Flavors used: `dev`, `prod`
- Runtime config mechanism: `--flavor <flavor>` (Flutter ≥ 3.19 auto-populates the `FLUTTER_APP_FLAVOR` dart-define; reading it explicitly via `--dart-define` is now rejected)
- Build outputs supported:
  - Debug APK (dev flavor) — daily development and QA
  - Release APK split-per-ABI (prod flavor) — direct sideload distribution
  - App Bundle / AAB (prod flavor) — Google Play submission
- Obfuscation: enabled for all prod release builds — symbols stored at `build/symbols/android-prod-<version>/` (AAB) and `build/symbols/android-prod-<version>-apk/` (APKs); built with `tool/build_release.ps1`, which also writes a `.sha256` for each file
- App name: `appName` in `assets/config/app_config.json` (per language) is the source. The Android launcher name in `android/app/src/<flavor>/res/values*/strings.xml` must match it (dev adds a suffix); `test/core/config/app_name_consistency_test.dart` checks this. In Dart the flavor adds `AppFlavorConfig.nameSuffix` (`guideline.md` §1.8).

---

## 16. UI System

- Theme source of truth: `lib/theme/theme.dart`
- Design tokens location: `lib/theme/theme.dart` (colors and text styles live in the same file)
- Shared widget strategy: `lib/widgets/` — CounterCard, CircularProgressWidget, TempleMalaCircle, CounterSelectionSheet, passphrase dialogs
- Accessibility expectations:
  - Minimum touch target: 48 × 48 dp; the counting tap area covers the full screen, far exceeding this
  - Color contrast: WCAG AA minimum (4.5:1 normal text, 3:1 large text)
  - Screen reader: TalkBack (Android) tested before each release
  - Text scale: layouts verified at 1.0×, 1.5×, 2.0× text scale

### Theme

- Material Design 3 (Material You)
- Material and Cupertino widgets come from the standalone `material_ui` and `cupertino_ui`
  packages (moved out of the Flutter SDK in 3.47). Import `package:material_ui/material_ui.dart`,
  never `package:flutter/material.dart`; the `migrate_design_widgets` lint enforces this.
- `MaterialApp.localizationsDelegates` must use `LocaleConfig.localizationsDelegates`, not the
  generated `AppLocalizations.localizationsDelegates` (the generated list still points at the old
  SDK Material/Cupertino delegates, so Malayalam and Sanskrit would lose their Material strings).
- Dark and light mode support
- Dynamic color on Android 12+ (API 31+)
- Portrait orientation locked at app startup via `SystemChrome.setPreferredOrientations`

---

## 17. Logging

- Logger implementation: `AppLogger` (`lib/core/logging/app_logger.dart`), built on `dart:developer` `log` — no logging package. `print` and `debugPrint` are not used. Only the error type is logged, never the error message.
- Log file location: console only; no persistent log files in production
- Log rotation policy: n/a (console-only logging)
- Verbose logging gate: `AppFlavorConfig.enableVerboseLogging` — `true` for dev, `false` for prod
- Sensitive data policy: user data (counter names, counts, timestamps) MUST NOT appear in log messages in any flavor; log operation names and error categories only

---

## 18. Testing Strategy

| Test Type | Scope | Notes |
|-----------|-------|-------|
| Unit | Mala maths (`core/utils/mala.dart`), `CountingNotifier` (increment logic, batching, recovery), `ExportService` (JSON serialization) | Pure Dart or in-memory sqflite; no platform dependencies |
| Widget | `CounterListScreen`, `CountingScreen` — tap interaction, progress bar updates, session timer display | ProviderScope with overridden in-memory providers |
| Integration | Full counting flow: create counter → tap 108 times → complete session → verify DB | sqflite in-memory |
| Integration | Import/export round-trip: export JSON → purge all data → import → verify data intact | — |
| Integration | Crash recovery: simulate kill mid-session → reopen app → verify session written to DB | — |
| Integration | DB migration: apply schema v1 through v3 → verify data integrity at each step | — |

### Test Layout

```text
test/
|-- models/          # Unit tests: mala calculation, goal progress, DailySummary grouping
|-- services/        # Unit tests: ExportService, SessionRecoveryService, NotificationService, ...
|-- repositories/    # Integration tests with in-memory sqflite; migration tests
|-- screens/         # Widget tests for all 6 screens
|-- helpers/         # Fake repositories, mock notification plugin, test database factory
`-- fixtures/        # Made-up backup files that lock the backup format (no real data)
```

### Critical Test Areas

- Mala calculation: `count ÷ malaSize` integer division produces correct completed rounds (default 108; 0 = no mala); ring mode selection
- Session crash recovery: SharedPreferences written every 5 taps or 5 seconds; DB written every 30 seconds or 20 taps; both write paths must be exercised
- Daily goal progress: sessions within the same calendar date aggregated correctly across midnight boundaries
- Database migration from v1 → v2 → v3 → v4 → v5
- Import parsing: malformed JSON rejected without corrupting existing database state
- Import compatibility: backups in the current format (`test/fixtures/backup_format_v1.json`) import and re-export unchanged; a backup with settings and running counts (`test/fixtures/backup_format_v1_settings.json`) restores them
- Backup extras: a full import replaces settings and all running counts (old running counts are cleared even when the file has none); a selected import replaces only the chosen counters' running counts and never changes settings
- Error boundary: sqflite open failure handled gracefully at startup

---

## 19. Operational Constraints

- Minimum supported OS: see `docs/PROJECT_PROFILE.md` §3 (Android 10, API 29)
- Performance constraints:
  - Cold startup target: under 2 seconds to first meaningful frame (release build, mid-range device)
  - Frame budget: 16 ms at 60 Hz; counting tap area is performance-critical; sustained jank above 5% is release-blocking
  - APK size budget: target < 30 MB for arm64 APK; hard limit 50 MB
  - Power budget: counting screen MUST NOT prevent deep sleep; display timer updates every 2 seconds; state writes every 5 seconds; DB writes every 30 seconds or 20 taps (not continuous 1-second polling)
- Regulatory or store constraints: Google Play Developer Policy (category: lifestyle / spirituality)
- Team constraints: single developer; GitHub CI runs checks only (format, l10n staleness, analyze, test) — see `docs/release_process.md` section 17; dependencies are updated by hand (no Dependabot, engineering standard §19.2); release builds, signing and golden tests run locally before every release
- CI deviations from the engineering standard §19 (kept on purpose):
  - Golden tests are skipped in CI (`--exclude-tags golden`). The reference images are made on Windows and only match there; CI runs on Linux. They run locally before each release.
- Offline constraints: no INTERNET permission in release manifest; all transitive dependencies audited for network activity

---

## 20. Decisions And Tradeoffs

| Decision | Chosen Option | Why | Tradeoff |
|----------|---------------|-----|----------|
| State management | Riverpod | Compile-safe; reactive; easy test overrides | Learning curve; more boilerplate than setState for simple cases |
| Database | sqflite | Full SQL control; WAL mode | Manual row mapping required; needs sqflite_ffi for desktop tests |
| Navigation | go_router | Type-safe routes; standard Flutter recommendation; supports future deep links | Over-engineered for 6 screens today; Navigator.push would suffice |
| Structure | Tier 1 layer-first | Single domain, single developer, 6 screens share all models | Would need migration to Tier 2 if major independent feature areas are added |
| Crash recovery | SharedPreferences + DB batching | Zero data loss guarantee | Dual-write path adds complexity; justified given spiritual practice context |
| Screen orientation | Portrait locked (`main.dart` + `android:screenOrientation="portrait"`); Android 16 large-screen opt-out (`PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY`) in the manifest; tablets and Chromebooks excluded in Play Console | Full-screen tap counting is designed for portrait; landscape offers no benefit | Cannot rotate; acceptable for the use case. Android 16 ignores orientation locks on screens >= 600dp unless opted out; the opt-out is ignored from API 37, so landscape on large screens (e.g. unfolded foldables) must be handled before targeting API 37 |
| Platform | Android only | Existing Android user base; preserves schema compatibility | No iOS or desktop coverage until a future release |

---

## 21. Known Risks And Follow-Ups

- Risk: `flutter_local_notifications` custom notification tone behavior differs between Android API levels (API ≥26 requires a new notification channel ID per tone change).
  Mitigation: document the limitation in the SettingsScreen UI.

- Risk: Power optimization strategies (2s display timer, 5s state updates, batched DB writes) must be re-validated in Flutter; different rendering pipeline may have different battery impact.
  Mitigation: profile on a physical mid-range device before release.

- Risk: a later change could break import of backups made by earlier app versions.
  Mitigation: `test/repositories/backup_format_test.dart` imports and re-exports a fixed made-up backup (`test/fixtures/backup_format_v1.json`); never edit that fixture to make a test pass.

- Risk: CI runs checks only and skips golden tests, so release builds, signing and golden tests depend on the local checklist in `docs/release_process.md`.
  Mitigation: every local-only step is listed in the release checklist (section 8).

---

## 22. Related Documents

- `README.md`
- `docs/guidelines/flutter_project_engineering_standard.md`
- `docs/guidelines/flutter_build_flavors_guide.md`
- `docs/release_process.md`
- `docs/security.md`
