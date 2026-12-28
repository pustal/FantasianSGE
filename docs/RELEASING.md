# Building release binaries

This is the full procedure for producing FantasianSGE binaries you can hand to
other people, platform by platform. For quick test builds, `tool/build_apple.sh`
(see [DEVELOPMENT.md](DEVELOPMENT.md)) is enough; this document is for real releases.

Flutter does not cross-compile desktop apps, so each binary is built on its own
operating system:

| Binary | Build on | Needs |
|---|---|---|
| macOS `.app` | a Mac | Xcode |
| iOS `.ipa` | a Mac | Xcode, and an Apple Developer account to install on devices |
| Windows `.exe` | Windows 10/11 | Visual Studio 2022 with *Desktop development with C++* |
| Linux / Steam Deck | Linux (x64) | `clang cmake ninja-build pkg-config libgtk-3-dev` |

The GitHub Actions workflow (`.github/workflows/build.yml`) builds all of them
unsigned on every push, which is a convenient way to get Windows and Linux
binaries without owning those machines.

---

## 1. Before every release

1. **Set the version in two places.** They must match.
   - `pubspec.yaml`: `version: 1.1.0+2`. The part before `+` is the version
     players see; the number after it must go up with every build you upload to
     Apple (App Store Connect rejects a repeated build number).
   - `lib/src/core/constants.dart`: `AppInfo.version = '1.1.0'`.
   Tag releases with that version (`1.1.0` or `v1.1.0`; the update checker reads
   both) and publish them as normal releases, not drafts or pre-releases: the app's
   update check only sees the latest *published* release. Keep the archive names the
   build scripts produce, since the checker picks each platform's download by them
   (`-macos-unsigned.zip`, `-windows-x64.zip`, `-linux-x64.tar.gz`).
2. **Check and test:**
   ```sh
   flutter pub get
   flutter analyze --no-fatal-infos
   flutter test
   ```
3. **Pass the build stamp** to every release build so the About screen shows
   when the binary was made. All commands below include it:
   ```sh
   STAMP="$(date -u '+%Y-%m-%d %H:%M UTC')"
   # ...then: --dart-define=FSGE_BUILD_STAMP="$STAMP"
   ```
   On Windows (PowerShell):
   ```powershell
   $STAMP = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm 'UTC'")
   ```
4. **Try the build with a real save** before publishing it: extract your own
   Apple Arcade save, check the slot list, and open the resulting `root.json` in
   Neo Dimension.

---

## 2. macOS

The app is **not sandboxed** (it must read FANTASIAN's container), so it cannot
go on the Mac App Store. It is distributed as a download, and there are two
levels of that.

### 2a. Unsigned (no Apple Developer account)

```sh
tool/build_macos_unsigned.sh
```

That produces `build/dist/FantasianSGE-<version>-<stamp>-macos-unsigned.zip`
(plus a `-skia` copy for older Intel Macs) and a *READ ME FIRST*. Recipients
must remove the quarantine flag once:

```sh
xattr -dr com.apple.quarantine /Applications/FantasianSGE.app
```

Fine for friends and testers. For a public release, sign and notarize it (2b),
or every user meets a "damaged / cannot be opened" warning.

### 2b. Signed and notarized (Apple Developer Program, 99 USD/year)

You need a **Developer ID Application** certificate. Create it once in Xcode:
*Settings > Accounts > (your Apple ID) > Manage Certificates > + > Developer ID
Application*.

Notarization also requires the **hardened runtime**. It is *not* on in the project,
because an ad-hoc build with it refuses to load its own frameworks and quits at
launch. Option B below adds it while signing (`--options runtime`), which is why it
is the recommended route. For Option A, add it in Xcode for the archive only.

**Option A: through Xcode (signs, notarizes and staples for you)**

1. Build once from the command line so Flutter generates its files, with the
   build stamp:
   ```sh
   flutter build macos --release --dart-define=FSGE_BUILD_STAMP="$STAMP"
   ```
2. `open macos/Runner.xcworkspace`.
3. Select the **Runner** target > *Signing & Capabilities*, and pick your **Team**
   (keep *Automatically manage signing* on).
   Then click **+ Capability > Hardened Runtime**. Don't commit that change:
   `tool/build_macos_unsigned.sh` refuses to build while it is on, since the
   unsigned build would not open with it.
4. Choose *Any Mac* as the destination, then *Product > Archive*.
   Xcode builds the Release configuration again; the `--dart-define` from step 1
   is kept because Flutter stores it in `macos/Flutter/ephemeral/`.
5. In the Organizer: *Distribute App > Direct Distribution* (called *Developer
   ID* in older Xcode). Xcode signs with your Developer ID, uploads to Apple's
   notary service, waits, and staples the ticket.
6. *Export* the notarized app, then zip it for upload:
   ```sh
   ditto -c -k --sequesterRsrc --keepParent FantasianSGE.app FantasianSGE-1.1.0-macos.zip
   ```

**Option B: entirely from the command line (recommended; easy to script)**

One-time: store notary credentials in your keychain. Use an *app-specific
password* from appleid.apple.com, and your Team ID from the developer portal:

```sh
xcrun notarytool store-credentials fsge-notary \
  --apple-id "you@example.com" --team-id ABCDE12345 --password "abcd-efgh-ijkl-mnop"
```

Each release:

```sh
flutter build macos --release --dart-define=FSGE_BUILD_STAMP="$STAMP"
APP="build/macos/Build/Products/Release/FantasianSGE.app"
IDENTITY="Developer ID Application: Your Name (ABCDE12345)"   # see: security find-identity -v -p codesigning

# Re-sign everything inside out with your identity, the hardened runtime and a
# secure timestamp (all three are required by the notary service).
find "$APP/Contents/Frameworks" -depth \( -name "*.framework" -o -name "*.dylib" \) \
  -exec codesign --force --options runtime --timestamp --sign "$IDENTITY" {} \;
codesign --force --options runtime --timestamp \
  --entitlements macos/Runner/Release.entitlements --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

# Notarize, staple, and package.
ditto -c -k --keepParent "$APP" FantasianSGE-notarize.zip
xcrun notarytool submit FantasianSGE-notarize.zip --keychain-profile fsge-notary --wait
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose "$APP"     # should say: accepted, source=Notarized Developer ID
ditto -c -k --sequesterRsrc --keepParent "$APP" FantasianSGE-1.1.0-macos.zip
```

If `notarytool` reports *Invalid*, read why with
`xcrun notarytool log <submission-id> --keychain-profile fsge-notary`; the usual
causes are a file signed without `--options runtime` or `--timestamp`.

**Check the result** on a Mac that never had the app: download the zip from
wherever you publish it, unzip, open. There must be no warning beyond "downloaded
from the internet, open?". The first time it reads the save, macOS 14 to 26 asks
to allow access to data from other apps; macOS 27 blocks it silently, and the app
then shows how to turn on Full Disk Access. Test on both if you can.

The release build is **universal** (Apple Silicon and Intel) by default; confirm
with `lipo -archs "$APP/Contents/MacOS/FantasianSGE"` (expect `x86_64 arm64`).

---

## 3. iOS / iPadOS

iOS installs only apps signed by a certificate Apple issued for that device, so
there is no unsigned release for iOS. Pick one route:

| Route | Account | Who can install | Lasts |
|---|---|---|---|
| Sideload the unsigned `.ipa` (`tool/build_ios_test.sh --device`) with Sideloadly/AltStore | free Apple ID | the person re-signing it | 7 days, then reinstall |
| Ad Hoc `.ipa` | paid | up to 100 registered devices per type per year | 1 year |
| TestFlight | paid | up to 10,000 testers by link or e-mail | 90 days per build |
| App Store | paid | everyone | until removed |

### Signing setup (paid account, once)

1. `open ios/Runner.xcworkspace`, select the **Runner** target >
   *Signing & Capabilities*, pick your **Team**, keep *Automatically manage
   signing* on. The bundle id is `com.pustal.fantasianSge`.
2. In App Store Connect (*Apps > +*), create the app with that bundle id
   (needed for TestFlight and the App Store, not for Ad Hoc).

### Build

```sh
# TestFlight / App Store:
flutter build ipa --release --export-method app-store \
  --dart-define=FSGE_BUILD_STAMP="$STAMP"

# Ad Hoc (devices registered in the developer portal):
flutter build ipa --release --export-method ad-hoc \
  --dart-define=FSGE_BUILD_STAMP="$STAMP"
```

The signed file is in `build/ios/ipa/`.

### Upload (TestFlight / App Store)

Either drag the `.ipa` into Apple's **Transporter** app, or:

```sh
xcrun altool --upload-app --type ios -f build/ios/ipa/*.ipa \
  --apiKey <KEY_ID> --apiIssuer <ISSUER_ID>
```

(The API key is created in App Store Connect > *Users and Access >
Integrations*; place the `.p8` file in `~/.appstoreconnect/private_keys/`.)

After processing (10 to 30 minutes) the build appears under *TestFlight*.

**Things App Store Connect will ask about:**

- **Encryption export compliance.** The app uses AES, only to read and write
  Neo Dimension save files. Answer the questionnaire for that use; Apple's page
  *Complying with Encryption Export Regulations* explains the categories. If you
  conclude it is exempt, add `ITSAppUsesNonExemptEncryption` = `NO` to
  `ios/Runner/Info.plist` and the question stops coming up each upload.
- **Privacy.** The app collects nothing and has no network code beyond opening
  links in the browser, so the privacy label is "Data Not Collected".
- **Review notes.** Explain that on iOS the app converts save files the player
  opens through Files, since reviewers will not have FANTASIAN saves. Attach a
  sample `root.json`.
- **Licence.** The project is GPL-3.0. The FSF considers App Store terms
  incompatible with the GPL for code other people contributed; as the sole
  copyright holder you can publish your own code there, but check this before
  accepting outside contributions you would then ship.

---

## 4. Windows

The Windows and Linux builds are optional helpers for the Steam side (see the
README); the Mac app is the main one.

**Quickest:** from Git Bash on a Windows machine, `tool/build_windows_test.sh`
runs the checks, builds, adds the Visual C++ runtime DLLs, and zips the result into
`build/dist/` with a *READ ME FIRST*. The steps below are what it does, for doing
it by hand or signing in between.

On a Windows machine with Flutter and Visual Studio 2022 (*Desktop development
with C++* workload):

```powershell
git clone https://github.com/pustal/FantasianSGE.git
cd FantasianSGE
flutter pub get
flutter test
$STAMP = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm 'UTC'")
flutter build windows --release --dart-define=FSGE_BUILD_STAMP="$STAMP"
```

The app is the **whole folder** `build\windows\x64\runner\Release\`:
`FantasianSGE.exe`, `flutter_windows.dll`, the plugin DLLs, the SQLite DLL and
the `data\` folder. The exe does not run without the rest.

1. **Add the Visual C++ runtime** so the app starts on PCs that never installed
   it: copy `msvcp140.dll`, `vcruntime140.dll` and `vcruntime140_1.dll` from
   `C:\Windows\System32` into the `Release` folder (Flutter's own Windows
   deployment guide recommends this).
2. **Zip it:**
   ```powershell
   Compress-Archive -Path build\windows\x64\runner\Release\* -DestinationPath FantasianSGE-1.1.0-windows-x64.zip
   ```
3. **Optional, code signing.** Unsigned, Windows SmartScreen shows "Windows
   protected your PC" on first launch (users click *More info > Run anyway*). With
   a code-signing certificate:
   ```powershell
   signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /a build\windows\x64\runner\Release\FantasianSGE.exe
   ```
   Sign before zipping. (`signtool` comes with the Windows SDK that Visual Studio
   installs.)
4. **Test on a clean PC** (or Windows Sandbox): unzip, run, check that "Use this
   PC's save" finds the Neo Dimension `root.json`.

---

## 5. Linux and Steam Deck

**Quickest:** `tool/build_linux_test.sh` runs the checks, builds, and packs a
`.tar.gz` into `build/dist/` with a *READ ME FIRST* that states the oldest glibc the
build runs on. By hand:

On an x64 Linux machine (Ubuntu 22.04 or later recommended):

```sh
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev
flutter build linux --release --dart-define=FSGE_BUILD_STAMP="$STAMP"
tar -C build/linux/x64/release -czf FantasianSGE-1.1.0-linux-x64.tar.gz bundle
```

As on Windows, the app is the whole `bundle/` folder: the `fantasian_sge`
executable plus `lib/` and `data/`.

**Building on an older distribution gives wider compatibility.** The binary is
linked against the build machine's glibc, so it will not start on systems older
than the one it was built on. The CI workflow builds on `ubuntu-latest`.

**Steam Deck (SteamOS):**

1. Switch to *Desktop Mode*, download and extract the `.tar.gz` (Dolphin:
   right-click > *Extract*).
2. Double-click `bundle/fantasian_sge`, or from Konsole: `./bundle/fantasian_sge`.
   SteamOS ships GTK 3, so nothing needs installing.
3. "Use this PC's save" looks in the Proton prefix
   (`~/.local/share/Steam/steamapps/compatdata/2844850/...`); run Neo Dimension
   once first so that folder exists.
4. Optional: *Add to Steam* (right-click the file) to launch it from Game Mode.

---

## 6. Publishing

1. Commit the version bump and tag it: `git tag v1.1.0 && git push --tags`.
2. On GitHub: *Releases > Draft a new release*, choose the tag, and attach:
   - `FantasianSGE-1.1.0-macos.zip` (notarized, or the unsigned zips with
     their READ ME)
   - `FantasianSGE-1.1.0-windows-x64.zip`
   - `FantasianSGE-1.1.0-linux-x64.tar.gz`
3. In the release notes, say which macOS zip to pick, what changed, and repeat
   the "back up your saves" advice.
4. iOS goes through TestFlight or the App Store, not GitHub (an `.ipa` there is
   useful only to people who sideload).
