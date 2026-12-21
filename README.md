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
- **Weekly trend**: three lines, each a weekly share of tracked prayers: **on time** (ada), **made up** (missed
  then made up, qada) and **Qiyam** (nights it was prayed), each with a dashed trend line and its overall percentage.
- Tap a past day to correct it. Use the menu to **export** or **import** your history as CSV (import replaces
  everything).

### Home-screen widgets
Long-press the home screen → Widgets → Prayer Tracker:
- **Ada**: today's prayers with their times; tap to tick.
- **Qada**: one button per prayer that works like the Ada buttons: unticked at the start of each prayer day.
  A tap makes up the newest missed one and ticks the button for today; a second tap the same day undoes it.
- **Ada and Qada**: both together, plus the next prayer and its time.

### Privacy
History and settings stay on the phone. There is no account, no server of our own and no analytics.

## Development

React Native with Expo (SDK 58, TypeScript). Architecture notes and project rules are in [CLAUDE.md](CLAUDE.md).
The `android/` folder is generated (`npx expo prebuild`), never edited by hand.

```bash
npm ci
npm test                    # unit and screen tests
npm run typecheck
npx expo run:android        # dev build on a device or emulator (needs the Android SDK)
```

### Updating from the Flutter app (1.x)

2.0 keeps the package name and signing key, so it installs over 1.x. On first start it copies the 1.x history
(prayers, made-up qada, menstruation days, cached times). Settings are not carried over: setup runs again
(choose **Skip** at starting qada to keep the copied history). Home-screen widgets have to be added again.

## Releasing

CI (`.gitlab-ci.yml`) builds only for `v*` tags, to save shared-runner minutes. For a test APK from a branch, use
**Build → Pipelines → Run pipeline**. A release is made from a tag:

1. Bump `version` and `android.versionCode` in `app.json` (the code must grow every release) and add a
   `## [2.1.0] - YYYY-MM-DD` section to [CHANGELOG.md](CHANGELOG.md).
2. Merge to `main`, then create the tag `v2.1.0` on `main` (**Code → Tags → New tag**).
3. The tag pipeline runs the typecheck and the tests, builds the APK with the release key, uploads it to the package
   registry and creates the GitLab release with that CHANGELOG section as its notes.

### GitHub Actions

`.github/workflows/android.yml` runs the typecheck and the full test suite on every pull request (no APK). Every
merge to `main` also builds the APK and publishes a GitHub release with it (**Releases** on the repo page), tagged
`v<app.json version>`, or `v<version>-<run number>` if that tag already exists. Its notes are that version's
CHANGELOG section, else GitHub's generated notes. Without the signing secrets the APK is debug-signed and the
release is marked pre-release: fine for testing, but it will not install over a release-signed app. Bump `version`
and `android.versionCode` in `app.json` to get a clean `vX.Y.Z` tag. **Actions → Android → Run workflow** builds an
APK artifact without releasing. Plain branch pushes run nothing. Add the same four values as below under
**Settings → Secrets and variables → Actions → New repository secret**.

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
