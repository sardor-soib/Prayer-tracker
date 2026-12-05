# CLAUDE.md
This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project
Minimal Android prayer tracker (Flutter 3.50.1 / Dart 3.14.0; iOS later). Package `uz.prayertracker.prayer_tracker`. Tracks ada (on-time) and qada (missed/make-up) prayers, with prayer times (Aladhan API), reminders, home widget, CSV export/import, and languages en / uz (Latin) / ru. Future modules (fasting, reading) plug in via `TrackerModule`.

Status: plan tasks 1-10 are done in code (core, prayer logic, app shell, l10n, Today screen, History screen, CSV export/import, reminders, setup flow and Settings, home widgets). Pending: Verify, then Release (APK build — first compile of the Kotlin widgets — and on-device checks). `README.md` is template text. `buildModules()` in `lib/modules.dart` returns `[PrayerModuleUi]`.

## Commands
Flutter is not on PATH by default: `export PATH=$PATH:~/flutter/bin`

```
flutter test                                   # full suite
flutter test test/core/box_repo_test.dart      # one file
flutter test test/core/box_repo_test.dart --plain-name "substring of test name"   # one test
flutter analyze                                # must report no issues
dart format .
flutter build apk --release                    # needs an Android SDK (none in the cloud env)
```

Project rule: before any APK build, `flutter analyze` must be clean AND the full test suite must pass.
Owner rule: while working, run only the tests for what changed; run the full suite once, right before each commit.

## Architecture
`lib/core` is module-agnostic. `lib/modules/<name>` holds one tracker each. `lib/modules.dart` `buildModules()` is the registry, in display order.

- `core/module.dart`: `TrackerModule` contract: `id`, `items(Settings)`, `allItems` (every item id regardless of settings, used to validate CSV import), `qadaItems(Settings)`, `prayerDay(now)`, `closeDay(date, repo, settings)` (must be idempotent), `setMenstrual(date, on)`.
- `core/db.dart`: `openAppDb({path, moduleMigrations, upgrades})` opens a versioned DB (ADR-012): version = `kDbUpgrades.length + 1`; `onCreate` runs core tables (`box`, `qada_log`, `day`), then each module's static SQL (`moduleMigrations` in `lib/modules.dart`, e.g. `PrayerModule.migrationSql`), then all upgrade steps; `onUpgrade` runs only missing steps; downgrade throws. A schema change = append a step to `kDbUpgrades`, never edit old steps.
- `core/box.dart`: `Box(module, item, date, state, generated)` with `BoxState {ada, qada, owed, menstrual, open}`. The primary key is (module, item, date).
- `core/box_repo.dart`: `BoxRepo` is the only reader/writer of history. It provides `set/setManual/get/owedCounts/owedDeltas/fillLatestOwed/undoLastFill/range/setMenstrual/isMenstrual/menstrualDates/replaceGenerated/replaceAll`.
- `core/day_check.dart`: `runDayCheck` closes each finished day exactly once per module. A module never checked starts at today (so a module added later owes nothing from before). It walks from `Settings.lastChecked(module)` up to, but not including, the module's current day, calling `closeDay`, and saves `lastChecked` once at the end (also when a close throws). It is safe to call on every app open.
- `core/settings.dart`: `Settings` is a `ChangeNotifier` over `SharedPreferences`. It also holds the per-module `lastChecked.<id>` and `firstDay` markers.
- `core/dates.dart`: `ymd/parseYmd/addDays`. `parseYmd` returns noon to avoid DST edges.
- `modules/prayer/prayer_rules.dart`: `allPrayers` (fajr, dhuhr, asr, maghrib, isha, witr, qiyam), `fardPrayers`, `DayTimes`, and `prayerDayOf`. The prayer day runs Fajr to Fajr: before Fajr it is still yesterday, and without times the boundary is midnight.
- `modules/prayer/prayer_module.dart`: `PrayerModule(repo, settings, timesFor)`. Its `closeDay` marks unticked fard (and witr, if enabled) as `owed`; on flagged days missing/open/owed become `menstrual` while `ada`/`qada` are kept (ADR-018). `setMenstrual(date,on)` applies the same rule immediately; unmark restores only `menstrual` boxes. `setAda` ticks and unticks, and unticking on a closed day makes the box `owed`.

- `core/app.dart`: `App` (MaterialApp, 3-tab shell, l10n delegates from `material_ui`). `core/app_scope.dart`: `AppScope` (db, repo, settings, modules, start, files = `CsvFiles` seam, default `const CsvFiles()`, faked in tests via `pumpApp(files:)`) and `StartWork` (serialized day check, then each `ModuleUi.onStart`).
- `core/notifications.dart`: `Notifications` seam over flutter_local_notifications (static plugin; `_ready` init is lazy and reset on failure so the next run retries; schedules `TZDateTime.from(at, tz.UTC)`, no tz database; `cancelAll` cancels pending only). Tests use `FakeNotifications` via `pumpApp(notifications:)` (`test/helpers/pump.dart`).
- `modules/prayer/reminders.dart`: pure `reminderPlan` (5 fard, after now, id = yyyyMMdd*10+index), `scheduleReminders` (cancel, cache-only times yesterday..+6, `askOnce`, exact else inexact, locale = `Settings.locale` else phone else en; never throws, logs error type only), `askOnce` (sets `remindersAsked` before asking). Wired from `PrayerModuleUi.onStart` after `times.refresh`. Manifest has the 3 reminder permissions and the plugin receivers; Gradle has desugaring and `compileSdk = 37`.
- `core/module_ui.dart`: `ModuleUi` is the UI side of a tracker (name, itemName, todaySection, settingsSection, setupSteps, historyData, onStart, defaults); `SetupStep(id, title, build(c, next))`. `core/ui/`: `theme.dart` (tokens, `AppColors`, bundled Rubik) and `item_row.dart`; module-agnostic.

- `core/history/`: History screen (`history_screen.dart`, By days / By prayer), `day_color.dart` (`dayColor`, `onTimeShare`, `onTimeSeries`: the weekly on-time trend), `grid_painter.dart` / `graph_painter.dart` (CustomPainter), `edit_day_sheet.dart` (modal edit of a closed day via `BoxRepo.setManual`, which clears the box's `qada_log` rows). `core/ui/l10n_dates.dart` holds the ARB date helpers.
- `core/csv.dart`: pure Dart. `exportCsv` / strict `parseCsv(text, known)` (6-column ADR-010 header, whole file validated, `null` = invalid), `kMaxCsvBytes` (10 MB). `core/csv_actions.dart`: `CsvFiles` (share_plus `share`, file_picker `pick`), `readCapped` (streams and stops at the cap when the file size is unknown), `exportHistory` / `importHistory` (confirm, then `BoxRepo.replaceAll`, then `start.run()`; `lastChecked`/`firstDay` untouched). Known limit: a menstrual-flagged date with no box rows is not exported.

- Home widgets (PLAN-009): `modules/prayer/widget_sync.dart` builds the widget JSON (`widgetData`, key `kWidgetKey`), pushes it (`syncWidget`, after Today writes, settings changes and each start chain) and handles taps (`handleTap`: only `prayertracker://tick|fill?item=&day=<current prayer day>` writes; `widgetCallback` is the background isolate entry: cache-only times, no day check, never closes the shared DB). Android side: `PrayerWidgets.kt` (Ada, Qada, Combined providers; Qada shows names only), `res/layout/widget_*.xml`, `res/xml/widget_*_info.xml`; tests in `widget_sync_test.dart` and `android_manifest_test.dart`.
- First run (PLAN-008): `App` shows `core/setup_flow.dart` `SetupFlow` until `Settings.setupDone`; `StartWork.run` is a no-op until then. `LanguageMenu` (setup header and Settings) lives there too. `core/settings_screen.dart` is the Settings tab. Prayer setup/Settings widgets are in `modules/prayer/prayer_settings.dart` (`kAladhanMethods`, location editor, method/school, gender, Witr/Qiyam, `PrayerSettingsSection`); `starting_qada_form.dart` is the starting-qada form and redo sheet; `locator.dart` is the location seam (`FakeLocator` in tests): `locate` (balanced accuracy, 30 s, falls back to the last known fix), `name` (phone geocoder via `geocoding`), `search` (Open-Meteo place search for City suggestions). The setup Location step auto-detects once when nothing is saved; a named place saves lat/lng plus city/country (coordinates win for times, the name is shown). Location/method/school changes call `PrayerModuleUi.timesChanged()` so the next chain force-refreshes times.

Flow: UI -> `PrayerModule`/`BoxRepo` -> sqflite. Day rollover happens only through `runDayCheck`.

## Invariants
- Qada is NEVER stored. It is the count of `owed` boxes. `fillLatestOwed` turns the newest owed box into `qada` and logs it in `qada_log`, and `undoLastFill` reverses that. The widget qada button uses `toggleLatestMissed` instead: it flips only the newest owed-or-qada box (owed <-> qada; a generated qada box without a `qada_log` row does not count), never older days; the widget shows it green once made up (`latestMissedMade`).
- Qiyam is never owed. It is not in `qadaItems`.
- One box per (module, item, date). Dates are `yyyy-MM-dd` local strings.
- Import replaces all history (`replaceAll`).
- No hard-coded user-visible strings outside `.arb` files (once l10n exists).
- No state-management or chart packages. Use `ChangeNotifier` + `ListenableBuilder`, and `CustomPainter` for charts.

## Key dependencies
sqflite (history DB), shared_preferences (settings), http (Aladhan API), geolocator + geocoding (location, fix naming), flutter_local_notifications + timezone (reminders), home_widget (Android widget), share_plus + file_picker (CSV export/import), intl + flutter_localizations (l10n). Dev: sqflite_common_ffi, flutter_lints.

## Testing
TDD. Tests use an in-memory sqflite DB via `test/helpers/db.dart` (`useFfi`, `memDb`). For `Settings`, call `SharedPreferences.setMockInitialValues`.

## Docs and workflow
- Authoritative requirements: `docs/superpowers/specs/2026-12-01-prayer-tracker-design.md`. Plan: `docs/superpowers/plans/2026-12-01-prayer-tracker.md`.
- `docs/requirements/sdlc-metadata.yml` is never hand-edited. Use the sdlc-state script.
- Git: work on local branch `feat/prayer-tracker`, and commit after each tested step. The GitLab remote is the private repo `sardor-soib/prayer-tracker`. Push only to `dev`, because the owner merges to main.
