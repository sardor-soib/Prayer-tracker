# CLAUDE.md
This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project
Minimal Android prayer tracker (Flutter 3.50.1 / Dart 3.14.0; iOS later). Package `uz.prayertracker.prayer_tracker`. Tracks ada (on-time) and qada (missed/make-up) prayers, with prayer times (Aladhan API), reminders, home widget, CSV export/import, and languages en / uz (Latin) / ru. Future modules (fasting, reading) plug in via `TrackerModule`.

Status: plan tasks 1-3 are done (core + prayer module logic); tasks 4-10 are pending. `lib/main.dart` and `test/widget_test.dart` are still the Flutter counter demo (replaced in Task 6), and `README.md` is template text. `buildModules()` in `lib/modules.dart` returns an empty list until Task 6 wires in `PrayerModule`.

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

## Architecture
`lib/core` is module-agnostic. `lib/modules/<name>` holds one tracker each. `lib/modules.dart` `buildModules()` is the registry, in display order.

- `core/module.dart`: `TrackerModule` contract: `id`, `items(Settings)`, `qadaItems(Settings)`, `prayerDay(now)`, `closeDay(date, repo, settings)` (must be idempotent).
- `core/db.dart`: `openAppDb({path, moduleMigrations, upgrades})` opens a versioned DB (ADR-012): version = `kDbUpgrades.length + 1`; `onCreate` runs core tables (`box`, `qada_log`, `day`), then each module's static SQL (`moduleMigrations` in `lib/modules.dart`, e.g. `PrayerModule.migrationSql`), then all upgrade steps; `onUpgrade` runs only missing steps; downgrade throws. A schema change = append a step to `kDbUpgrades`, never edit old steps.
- `core/box.dart`: `Box(module, item, date, state, generated)` with `BoxState {ada, qada, owed, menstrual, open}`. The primary key is (module, item, date).
- `core/box_repo.dart`: `BoxRepo` is the only reader/writer of history. It provides `set/get/owedCounts/fillLatestOwed/undoLastFill/range/setMenstrual/isMenstrual/menstrualDates/replaceGenerated/replaceAll`.
- `core/day_check.dart`: `runDayCheck` closes each finished day exactly once per module. A module never checked starts at today (so a module added later owes nothing from before). It walks from `Settings.lastChecked(module)` up to, but not including, the module's current day, calling `closeDay` and then advancing `lastChecked`. It is safe to call on every app open.
- `core/settings.dart`: `Settings` is a `ChangeNotifier` over `SharedPreferences`. It also holds the per-module `lastChecked.<id>` and `firstDay` markers.
- `core/dates.dart`: `ymd/parseYmd/addDays`. `parseYmd` returns noon to avoid DST edges.
- `modules/prayer/prayer_rules.dart`: `allPrayers` (fajr, dhuhr, asr, maghrib, isha, witr, tahajjud), `fardPrayers`, `DayTimes`, and `prayerDayOf`. The prayer day runs Fajr to Fajr: before Fajr it is still yesterday, and without times the boundary is midnight.
- `modules/prayer/prayer_module.dart`: `PrayerModule(repo, settings, timesFor)`. Its `closeDay` marks unticked fard (and witr, if enabled) as `owed`; on flagged days missing/open/owed become `menstrual` while `ada`/`qada` are kept (ADR-018). `setMenstrual(date,on)` applies the same rule immediately; unmark restores only `menstrual` boxes. `setAda` ticks and unticks, and unticking on a closed day makes the box `owed`.

Flow: UI -> `PrayerModule`/`BoxRepo` -> sqflite. Day rollover happens only through `runDayCheck`.

## Invariants
- Qada is NEVER stored. It is the count of `owed` boxes. `fillLatestOwed` turns the newest owed box into `qada` and logs it in `qada_log`, and `undoLastFill` reverses that.
- Tahajjud is never owed. It is not in `qadaItems`.
- One box per (module, item, date). Dates are `yyyy-MM-dd` local strings.
- Import replaces all history (`replaceAll`).
- No hard-coded user-visible strings outside `.arb` files (once l10n exists).
- No state-management or chart packages. Use `ChangeNotifier` + `ListenableBuilder`, and `CustomPainter` for charts.

## Key dependencies
sqflite (history DB), shared_preferences (settings), http (Aladhan API), geolocator (location), flutter_local_notifications + timezone + flutter_timezone (reminders), home_widget (Android widget), share_plus + file_picker (CSV export/import), intl + flutter_localizations (l10n). Dev: sqflite_common_ffi, flutter_lints.

## Testing
TDD. Tests use an in-memory sqflite DB via `test/helpers/db.dart` (`useFfi`, `memDb`). For `Settings`, call `SharedPreferences.setMockInitialValues`.

## Docs and workflow
- Authoritative requirements: `docs/superpowers/specs/2026-12-01-prayer-tracker-design.md`. Plan: `docs/superpowers/plans/2026-12-01-prayer-tracker.md`.
- `docs/requirements/sdlc-metadata.yml` is never hand-edited. Use the sdlc-state script.
- Git: work on local branch `feat/prayer-tracker`, and commit after each tested step. The GitLab remote is the private repo `sardor-soib/prayer-tracker`. Push only to `dev`, because the owner merges to main.
