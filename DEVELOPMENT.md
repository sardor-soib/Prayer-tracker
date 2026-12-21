# Development

Notes for building and releasing Prayer Tracker. The app itself is described in [README.md](README.md).

React Native with Expo (SDK 58, TypeScript). Architecture notes and project rules are in [CLAUDE.md](CLAUDE.md).
The `android/` folder is generated (`npx expo prebuild`), never edited by hand.

```bash
npm ci
npm test                    # unit and screen tests
npm run typecheck
npx expo run:android        # dev build on a device or emulator (needs the Android SDK)
```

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

## Updating from the Flutter app (1.x)

2.0 keeps the package name and signing key, so it installs over 1.x. On first start it copies the 1.x history
(prayers, made-up qada, menstruation days, cached times). Settings are not carried over: setup runs again
(choose **Skip** at starting qada to keep the copied history). Home-screen widgets have to be added again.
