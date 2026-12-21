# Changelog

All notable changes to Prayer Tracker. Versions follow `version` in `app.json`; the release pipeline
publishes the section whose heading matches the tag (`v1.0.0` → `## [1.0.0]`).

## [2.0.2] - 2026-12-21

### Fixed
- **Bottom menu**: it sits above the phone's navigation buttons instead of under them; the setup buttons too.

## [2.0.1] - 2026-12-21

### Fixed
- **Faster**: ticks show at once, reminders are only rescheduled when prayer times or the language change,
  History draws its grid in one pass, and starting qada and CSV import save in batches.
- **Widgets**: tapping anywhere outside a button opens the app again; buttons fill the width and are as big as
  in 1.x; the background is slightly see-through again.
- **First open**: the splash screen stays until the app is ready, instead of a black screen.
- **Today**: the qada buttons sit in two rows of three on every screen width.
- **History**: a more compact layout, so it needs less scrolling.
- **Reminders**: they keep coming when only the widget is used, come back after a force stop, and are on time
  again on Android 12+ (exact alarms, as in 1.x).
- **CSV import**: missed prayers in the file's past days count as owed, and the history start moves to the file.
- **Prayer settings**: a second change made while times were loading is no longer lost; times around the 1st of
  the month stay available.
- **Starting qada redo**: earlier make-ups keep their own day, and History no longer shows filler as made up.
- **Saves and start-up**: a busy database waits instead of failing, and a failed open or 1.x history copy is
  retried.

## [2.0.0] - 2026-12-21

Rebuilt with React Native and Expo. Updating from 1.x keeps your history (settings are set up again).

### Changed
- **Qada widget**: its buttons now work like the prayer buttons: each starts unticked every prayer day. A tap
  makes up the newest missed prayer and ticks the button for today; a second tap the same day undoes it.
- **History trend**: separate lines for prayers on time, made up and Qiyam, each with a dashed trend line.
- **App icon**: the crescent and tick are centred inside the safe zone, so round launcher icons show them whole.

## [1.0.1] - 2026-12-05

### Fixed
- **Qada widget**: with Custom starting counts, a prayer you never made up no longer shows as made up, and
  tapping it no longer adds a prayer you never owed.
- **Widgets**: if the app hasn't been opened for two days, the widgets now show the app icon (tap to open
  the app) instead of an old day whose taps were ignored.
- Opening the app after a long break is faster; so is redoing the starting qada with large numbers.

### Changed
- Removed an unused library, so the app is slightly smaller.

## [1.0.0] - 2026-12-05

First public release (Android).

### Track your prayers
- **Today screen**: tick each of the five daily prayers when you pray it on time (ada). The current prayer is
  highlighted and its start time shown.
- **Automatic qada**: prayers left unticked become qada (owed) at the next Fajr. Tap a prayer's qada button
  each time you make one up; the newest owed one is cleared first. A snackbar lets you undo.
- **Witr and Qiyam** (optional): Witr is wajib in the Hanafi school and becomes qada if missed; Qiyam
  (Tahajjud) is tracked but never owed. Qiyam's time is one hour before Fajr.
- **Starting qada**: enter the prayers you already owe when you set up, or redo it later from Settings.
- **Women**: mark menstruation days; prayers on those days are not owed.

### Prayer times
- Times from the Aladhan service for your location, cached for the whole month so the app works offline.
- Every Aladhan calculation method, plus **Custom angles** (your own Fajr and Isha angles), and Hanafi or
  Standard Asr.
- Location by GPS (city name filled in automatically) or by typing a city with suggestions. Only the rounded
  coordinates (about 1 km) or the city name are sent.
- Optional reminders when each prayer starts.

### History
- A year-long calendar grid: by days (all prayers) or by prayer. Tap a past day to correct it.
- **On-time trend**: the weekly share of prayers prayed on time, with the overall percentage.
- Export and import your full history as CSV.

### Home-screen widgets
- **Ada**, **Qada** and **Ada and Qada** widgets with previews in the widget picker. Tick prayers without
  opening the app; the qada button toggles the latest missed prayer as made up.

### Other
- English, Uzbek (Latin) and Russian.
- A short introduction on first launch (also under Settings → How it works).
- New app icon.
- All data stays on the phone; there is no account and no analytics.
