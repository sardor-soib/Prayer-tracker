# CLAUDE.md
This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project
Minimal Android prayer tracker, React Native + Expo (SDK 58, TypeScript; iOS later). Package
`uz.prayertracker.prayer_tracker` (same as the Flutter 1.x app it replaced in 2.0, same signing key). Tracks ada
(on-time) and qada (missed/make-up) prayers, with prayer times (Aladhan API), reminders, home widgets, CSV
export/import, and languages en / uz (Latin) / ru.

## Commands
```
npm ci
npm test                                   # full suite (jest-expo; logic tests use node:sqlite, Node >= 22.5)
npx jest test/core.test.ts -t "substring"  # one test
npm run typecheck                          # must report no errors
npx expo export --platform android         # bundles the JS: catches bad imports without an Android SDK
npx expo prebuild --platform android       # generates android/ (gitignored); CI does this before gradle
```
Add packages with `EXPO_OFFLINE=1 npx expo install <pkg>` (SDK-matched versions; api.expo.dev is blocked in the
cloud env). Project rule: before any APK build, typecheck and the full suite must pass. Owner rule: while working,
run only the tests for what changed; run the full suite once, right before each commit, and confirm it passes
before every push. Before each commit, also review the change with the installed review skills (code-review,
ponytail-review, security-review; the UX audit for UI changes) and fix what they find.

## Architecture
- `src/core` (module-agnostic, pure TS, unit-tested): `db.ts` (`Db` interface: run/all/tx; `migrate` with
  `PRAGMA user_version`, v1 schema + append-only `UPGRADES`), `boxRepo.ts` (only reader/writer of history),
  `settings.ts` (kv table, sync getters, write-through setters, `subscribe`), `dayCheck.ts`, `csv.ts`,
  `history.ts` (`dayColor`, `share`, `weekly`, `trendLines`, `linearTrend`), `i18n.ts` (JSON tables in
  `src/l10n`, `{name}` placeholders), `legacy.ts` (one-time copy of the Flutter DB), `dates.ts`, `module.ts`.
- `src/prayer`: `rules.ts` (prayers, `prayerDayOf`: Fajr to Fajr), `prayerModule.ts` (closeDay, setAda,
  setMenstrual, applyStartingQada), `startingQada.ts`, `times.ts` (Aladhan, month cache), `reminders.ts`,
  `widgetData.ts` (pure widget model + `applyTap`), `widget.tsx` (react-native-android-widget UI, `syncWidgets`,
  headless `widgetTaskHandler`, registered in `index.ts`).
- `src/app` (platform seams): `sqlite.ts` (expo-sqlite `Db`, legacy file import), `env.ts` (`Env`: db, repo,
  settings, times, prayer; `run()` = serialized start chain: times refresh -> day check -> reminders -> widgets;
  `wrote()` = bump after a write, widget sync debounced (`syncSoon`); reminders reschedule only when `remindersSig` changes; `openEnv()` singleton shared by app and widget task),
  `notifier.ts`, `locator.ts`, `csvFiles.ts`, `time.ts`.
- Speed: bulk writes go through `insertBoxes` (multi-row INSERT); the History grid is `DayGrid` (a few grouped paths), memoized.
- `src/ui`: screens (`TodayScreen`, `HistoryScreen` + `TrendGraph` + `EditDaySheet`, `SettingsScreen`,
  `SetupFlow`, `IntroScreen`, `StartingQadaForm`, `prayerSettings`), `kit.tsx` (Txt, Card, Btn, ListRow,
  SwitchRow, Segmented, Field, Sheet, Picker, Confirm, toast), `theme.ts` (the only place raw colours live),
  `ctx.tsx` (`useEnv` re-renders on `env.version`, `useLoad`, `useColors`).
- `plugins/withReleaseSigning.js`: release signing from CI env vars. App config in `app.json` (widgets, icons).

## Invariants
- Qada is NEVER stored. It is the count of `owed` boxes. `fillLatestOwed` turns the newest owed box into `qada`
  and logs it in `qada_log` with the prayer `day` of the fill; `undoLastFill` reverses that.
- Qada widget buttons are per prayer day, like the Ada buttons: `toggleDayFill` undoes a fill made that day,
  else makes up the newest owed one; `filledOn(day)` decides the ticked look, so a new prayer day starts unticked.
- Qiyam is never owed. One box per (module, item, date). Dates are `yyyy-MM-dd` local strings.
- Import replaces all history (`replaceAll`). Day rollover happens only through `runDayCheck`.
- No hard-coded user-visible strings outside `src/l10n/*.json`. No state-management or chart packages:
  `useSyncExternalStore` over `Env`, and react-native-svg for charts.

## Workflow
- CI: GitHub Actions `.github/workflows/android.yml` (PRs: checks only; merge to main: APK + GitHub release tagged v<app.json version>, or -<run> if taken; manual run: APK artifact).
- Git: the GitLab remote is the private repo `sardor-soib/prayer-tracker` (real home; CI and releases); the owner
  merges to main. GitHub `sardor-soib/Prayer-tracker` is a copy.
- `README.md` is for app users (features, install); build, CI and release notes live in `DEVELOPMENT.md`.
- `design-system/` holds the visual reference (tokens in `src/ui/theme.ts` follow it).
