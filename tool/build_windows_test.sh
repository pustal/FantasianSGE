#!/usr/bin/env bash
#
# Builds the Windows helper build of FantasianSGE and zips it into build/dist,
# with a READ ME FIRST beside it.
#
# FantasianSGE is a Mac-first app; on Windows it is a helper for the Steam
# side: it finds Neo Dimension's save and installs a converted root.json there,
# with a backup. Reading or writing the Apple Arcade save happens on a Mac.
#
# **It has to run on Windows**, from Git Bash (it ships with Git for Windows),
# with Visual Studio 2022's "Desktop development with C++" workload. Flutter
# shells out to MSBuild; there is no cross-compilation from macOS or Linux.
#
# Usage:
#   tool/build_windows_test.sh [--skip-checks] [extra flutter build arguments]
#
#   --skip-checks   skip `flutter analyze` and `flutter test`
#
# Anything else is passed through to `flutter build windows --release`.
#
# The zip is unsigned, so SmartScreen warns once on first launch; the READ ME
# explains it. To sign it, see docs/RELEASING.md.

# shellcheck source=tool/build_common.sh
source "$(dirname "$0")/build_common.sh"

case "$(uname -s)" in
  MINGW* | MSYS* | CYGWIN*) ;;
  *) die "The Windows build has to be made on Windows (from Git Bash); Flutter does not cross-compile it." ;;
esac

SKIP_CHECKS=0
if [[ "${1:-}" == "--skip-checks" ]]; then
  SKIP_CHECKS=1
  shift
fi

readonly NAME="FantasianSGE"

# The executable's name is CMake's to decide; read it rather than assume it.
BINARY_NAME="$(sed -n 's/^set(BINARY_NAME "\(.*\)")$/\1/p' windows/CMakeLists.txt)"
readonly BINARY_NAME
[[ -n "$BINARY_NAME" ]] || die "Could not read BINARY_NAME from windows/CMakeLists.txt."
readonly EXE="$BINARY_NAME.exe"

# Renaming the executable poisons the CMake cache: its install prefix keeps the
# generator expression for the old target name, and every install rule then
# fails with "No target <old name>". The executable was renamed to
# FantasianSGE.exe, so a cache from an earlier build would hit exactly this.
# Remove only the Windows cache, and only when it disagrees with BINARY_NAME.
for cache in build/windows/CMakeCache.txt build/windows/*/CMakeCache.txt; do
  [[ -f "$cache" ]] || continue
  if grep -q 'TARGET_FILE_DIR:' "$cache" && ! grep -q "TARGET_FILE_DIR:$BINARY_NAME>" "$cache"; then
    echo "==> removing a CMake cache configured for a different executable name"
    rm -rf "$(dirname "$cache")"
  fi
done

run_checks "$SKIP_CHECKS"

step "flutter build windows --release ($BUILD_STAMP) $*"
flutter build windows --release "$STAMP_DEFINE" "$@"

# Globbed: the architecture folder is x64 or arm64.
BUNDLE=""
for candidate in build/windows/*/runner/Release; do
  if [[ -f "$candidate/$EXE" ]]; then
    BUNDLE="$candidate"
    break
  fi
done
readonly BUNDLE
[[ -n "$BUNDLE" ]] || die "The build reported success but no Release folder with $EXE is under build/windows/*/runner/."

ARCH="$(basename "$(dirname "$(dirname "$BUNDLE")")")"
readonly ARCH

step "Adding the Visual C++ runtime"
# Flutter's Windows apps need these three DLLs. PCs that never installed the
# Visual C++ Redistributable lack them, and the app then fails to start with a
# "VCRUNTIME140_1.dll was not found" dialog. Flutter's deployment guide
# recommends shipping them beside the executable, from System32.
readonly SYSTEM32="${WINDIR:-/c/Windows}/System32"
for dll in msvcp140.dll vcruntime140.dll vcruntime140_1.dll; do
  if [[ -f "$SYSTEM32/$dll" ]]; then
    cp -f "$SYSTEM32/$dll" "$BUNDLE/"
    echo "    $dll"
  else
    echo "!! $dll not found in $SYSTEM32; players without the Visual C++ runtime will need it." >&2
  fi
done

readonly ZIP="$OUT/$NAME-$VERSION-$STAMP_SLUG-windows-$ARCH.zip"
# Older zips go, so the wrong build is never the one picked up.
rm -f "$OUT"/$NAME-*-windows-*.zip

cat > "$OUT/READ ME FIRST (Windows).txt" <<NOTE
FantasianSGE $VERSION - Windows ($ARCH)
====================================

Built $BUILD_STAMP. The same value is on the About screen, after "Build".

WHAT THIS BUILD IS FOR
----------------------

FantasianSGE works on Apple Arcade saves, which live on a Mac, so the Mac app
is the main one. This build is a helper for the Steam side:

  * It finds FANTASIAN Neo Dimension's save on this PC and installs a converted
    root.json there, keeping a backup of the old one.
  * It converts a FANTASIAN save folder (or a zip of it) copied from a Mac.

It cannot reach the Apple Arcade save itself, and putting a save back into
Apple Arcade needs the Mac app.

INSTALLING
----------

  1. If the zip was downloaded, right-click it, choose Properties, tick
     "Unblock" if it is there, and click OK. Then extract the whole zip.
     Keep the files together: $EXE needs the DLLs and the data folder beside
     it.
  2. Run $EXE. Windows may say "Windows protected your PC": click
     "More info", then "Run anyway". That is because the build is not signed,
     not because anything is wrong with it, and it is asked once.

Run Neo Dimension and save once before using it, so its save folder exists.
NOTE

step "Packaging"
# PowerShell rather than zip, which Git Bash does not ship. -Force so a rerun
# overwrites instead of failing halfway.
powershell.exe -NoProfile -Command \
  "Compress-Archive -Path '$BUNDLE\\*' -DestinationPath '$ZIP' -Force"
[[ -f "$ZIP" ]] || die "Compress-Archive reported success but $ZIP is not there."

step "What was built"
du -sh "$BUNDLE" | sed 's/^/    bundle: /'
du -h "$ZIP" | sed 's/^/    zip:    /'

echo
echo "Built $ZIP"
echo "Hand it round with '$OUT/READ ME FIRST (Windows).txt'."
