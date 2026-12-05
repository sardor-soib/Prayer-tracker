# Prayer Tracker

A minimal Android app for keeping track of the five daily prayers: which ones you prayed on time (ada) and
how many missed prayers (qada) you still have to make up. English, Uzbek (Latin) and Russian.

## Install

1. Open the project's **Deploy → Releases** page on GitLab and download `prayer-tracker-vX.Y.Z.apk` from the
   latest release.
2. Open the file on your phone. Android asks once to allow installs from your browser or file manager; allow it.
3. Newer releases install over the old one and keep your history (they are signed with the same key).

Android 7.0 or newer is supported.

## How it works

### First launch
A short introduction, then four steps: **location**, **calculation method** (and Asr school), **gender**
(women can mark menstruation days) and **extra prayers** (Witr, Qiyam), and optionally the qada you already owe.
Everything can be changed later in Settings.

### The prayer day
A prayer day runs from **Fajr to the next Fajr**, so Isha after midnight still counts for the evening before.

### Ada and qada
- On the **Today** screen, tick each prayer you prayed on time. Ticks can be undone until the day closes.
- When the day closes (at the next Fajr), every unticked obligatory prayer becomes **owed**. Qada is simply
  the number of owed prayers; nothing else is stored.
- Each time you make up a prayer, tap its **qada button**: the newest owed prayer of that kind is marked as
  made up. The snackbar offers **Undo**.
- **Witr** (Hanafi wajib) is owed like the fard prayers. **Qiyam** (Tahajjud) is tracked but never owed; its
  time is shown one hour before Fajr.
- On days marked as **menstruation**, missed prayers are not owed.

### Prayer times
Times come from the [Aladhan](https://aladhan.com) API for your location and the method you choose, and a
whole month is cached, so the app keeps working offline. Choose **Custom angles** to set your own Fajr and
Isha angles (10°–25°), for example to match a local authority's timetable. Only rounded coordinates
(about 1 km) or your city name leave the phone.

### History
- **By days**: one square per day, coloured by how many obligatory prayers were on time, made up or owed.
- **By prayer**: the same grid for a single prayer.
- **On-time trend**: the weekly share of prayers prayed on time, with the overall percentage.
- Tap a past day to correct it. Use the menu to **export** or **import** your history as CSV (import replaces
  everything).

### Home-screen widgets
Long-press the home screen → Widgets → Prayer Tracker:
- **Ada**: today's prayers with their times; tap to tick.
- **Qada**: one button per prayer; a tap marks the latest missed one as made up, a second tap undoes it.
- **Ada and Qada**: both together, plus the next prayer and its time.

### Privacy
History and settings stay on the phone. There is no account, no server of our own and no analytics.

## Development

Flutter 3.50.1 (Dart 3.14). Architecture notes and project rules are in [CLAUDE.md](CLAUDE.md).

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release   # debug-signed unless the release key variables below are set
```

## Releasing

CI (`.gitlab-ci.yml`) builds only for `v*` tags, to save shared-runner minutes. For a test APK from a branch, use
**Build → Pipelines → Run pipeline**. A release is made from a tag:

1. Bump `version:` in `pubspec.yaml` (e.g. `1.1.0+2`; the number after `+` must grow every release) and add a
   `## [1.1.0] - YYYY-MM-DD` section to [CHANGELOG.md](CHANGELOG.md).
2. Merge to `main`, then create the tag `v1.1.0` on `main` (**Code → Tags → New tag**).
3. The tag pipeline runs analyze and the tests, builds the APK with the release key, uploads it to the package
   registry and creates the GitLab release with that CHANGELOG section as its notes.

### Release signing key

Android only installs an update over an existing app if both are signed with the **same key**, so the key is
made once and kept forever. Losing it means users must uninstall (and lose data unless exported) to update.

Create it once, on your own computer (needs a JDK for `keytool`):

```bash
keytool -genkeypair -v -keystore prayer-release.jks -alias prayer -keyalg RSA -keysize 4096 -validity 10000
```

It asks for a keystore password and your name/organisation. Use the same password when it asks for the key
password. Then turn the file into one line of text:

```bash
base64 -w0 prayer-release.jks > prayer-release.jks.b64     # macOS: base64 -i prayer-release.jks -o prayer-release.jks.b64
```

Add four variables in GitLab under **Settings → CI/CD → Variables** (Visibility: **Masked**; tick **Protected**
only if `v*` tags are protected under Settings → Repository → Protected tags):

| Variable | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | contents of `prayer-release.jks.b64` |
| `ANDROID_KEYSTORE_PASSWORD` | the keystore password |
| `ANDROID_KEY_ALIAS` | `prayer` |
| `ANDROID_KEY_PASSWORD` | the key password (same as the keystore password) |

Keep `prayer-release.jks` and its password in a password manager or another safe place outside the repository.
Never commit them.
