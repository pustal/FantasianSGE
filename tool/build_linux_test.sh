#!/usr/bin/env bash
#
# Builds the Linux / Steam Deck helper build of FantasianSGE and packs it as a
# .tar.gz in build/dist, with a READ ME FIRST beside it.
#
# FantasianSGE is a Mac-first app; on Linux it is a helper for the Steam side:
# it finds Neo Dimension's save in the Proton prefix and installs a converted
# root.json there, with a backup. Reading or writing the Apple Arcade save
# itself still happens on a Mac.
#
# **It has to run on Linux** (x64 for a Steam Deck), with the GTK development
# headers. Flutter drives CMake and pkg-config against the host. On Debian and
# Ubuntu:
#
#   sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev
#
# The bundle links against the build machine's glibc and will not start on a
# system with an older one, so build on the oldest distribution you want to
# support (the READ ME states the version this build needs).
#
# Usage:
#   tool/build_linux_test.sh [--skip-checks] [extra flutter build arguments]
#
#   --skip-checks   skip `flutter analyze` and `flutter test`
#
# Anything else is passed through to `flutter build linux --release`.

# shellcheck source=tool/build_common.sh
source "$(dirname "$0")/build_common.sh"

[[ "$(uname -s)" == "Linux" ]] ||
  die "The Linux build has to be made on Linux; Flutter does not cross-compile it."

SKIP_CHECKS=0
if [[ "${1:-}" == "--skip-checks" ]]; then
  SKIP_CHECKS=1
  shift
fi

readonly NAME="FantasianSGE"

# The executable's name is CMake's to decide; read it rather than assume it.
BINARY_NAME="$(sed -n 's/^set(BINARY_NAME "\(.*\)")$/\1/p' linux/CMakeLists.txt)"
readonly BINARY_NAME
[[ -n "$BINARY_NAME" ]] || die "Could not read BINARY_NAME from linux/CMakeLists.txt."

# A configure that failed on a missing dependency leaves a CMake cache whose
# install prefix is /usr/local, and every later build then "succeeds" by
# installing there instead of into the bundle. The template always ends the
# prefix in /bundle, so anything else is such a leftover: remove it.
for cache in build/linux/*/*/CMakeCache.txt; do
  [[ -f "$cache" ]] || continue
  prefix="$(sed -n 's/^CMAKE_INSTALL_PREFIX:PATH=//p' "$cache")"
  if [[ "$prefix" != */bundle ]]; then
    echo "==> removing a stale CMake cache that would install to '${prefix:-<unset>}'"
    rm -rf "$(dirname "$cache")"
  fi
done

run_checks "$SKIP_CHECKS"

step "flutter build linux --release ($BUILD_STAMP) $*"
flutter build linux --release "$STAMP_DEFINE" "$@"

# Globbed: the architecture folder is x64 on a PC or Steam Deck, arm64 on ARM.
BUNDLE=""
for candidate in build/linux/*/release/bundle; do
  if [[ -x "$candidate/$BINARY_NAME" ]]; then
    BUNDLE="$candidate"
    break
  fi
done
readonly BUNDLE
[[ -n "$BUNDLE" ]] || die "The build reported success but no bundle with $BINARY_NAME is under build/linux/*/release/."

ARCH="$(basename "$(dirname "$(dirname "$BUNDLE")")")"
readonly ARCH
readonly FOLDER="$NAME-$VERSION-$STAMP_SLUG-linux-$ARCH"
readonly ARCHIVE="$OUT/$FOLDER.tar.gz"

# The newest glibc symbol version the executable and its libraries ask for:
# the oldest glibc a target system can have. Worked out from the binaries, so
# the READ ME states what this build really needs, not what the host has.
min_glibc() {
  local file
  for file in "$BUNDLE/$BINARY_NAME" "$BUNDLE"/lib/*.so; do
    objdump -T "$file" 2>/dev/null | grep -o 'GLIBC_[0-9.]*' || true
  done | sed 's/GLIBC_//' | sort -t. -k1,1n -k2,2n -k3,3n -u | tail -1
}
GLIBC="$(min_glibc)"
readonly GLIBC

# Older archives go, so the wrong build is never the one picked up.
rm -f "$OUT"/$NAME-*-linux-*.tar.gz

cat > "$OUT/READ ME FIRST (Linux).txt" <<NOTE
FantasianSGE $VERSION - Linux and Steam Deck ($ARCH)
==================================================

Built $BUILD_STAMP. The same value is on the About screen, after "Build".

WHAT THIS BUILD IS FOR
----------------------

FantasianSGE works on Apple Arcade saves, which live on a Mac, so the Mac app
is the main one. This build is a helper for the Steam side:

  * It finds FANTASIAN Neo Dimension's save on this machine (on a Steam Deck,
    inside the Proton folder) and installs a converted root.json there, keeping
    a backup of the old one.
  * It converts a FANTASIAN save folder (or a zip of it) copied from a Mac.

It cannot reach the Apple Arcade save itself, and putting a save back into
Apple Arcade needs the Mac app.

INSTALLING
----------

  1. On a Steam Deck, switch to Desktop Mode.
  2. Unpack it somewhere you can keep it:

         tar -xzf $FOLDER.tar.gz

     Keep the files together: ./$BINARY_NAME needs the lib/ and data/ folders
     beside it.
  3. Run $FOLDER/$BINARY_NAME (double-click it, or run it from a terminal).
  4. Optional: right-click it and "Add to Steam" to start it from Game Mode.

Run Neo Dimension and save once before using it, so its save folder exists.

Needs glibc ${GLIBC:-(unknown)} or newer and the GTK 3 runtime, which SteamOS and
desktop distributions already have. On a minimal Debian or Ubuntu:

    sudo apt install libgtk-3-0

There is no signature and no installer; nothing has to be unblocked.
NOTE

step "Packaging"
# Renamed inside the archive, so unpacking gives a folder named after the
# build instead of a bare "bundle".
readonly STAGE="$OUT/.stage-$STAMP_SLUG"
rm -rf "$STAGE"
mkdir -p "$STAGE"
cp -a "$BUNDLE" "$STAGE/$FOLDER"
tar -czf "$ARCHIVE" -C "$STAGE" "$FOLDER"
rm -rf "$STAGE"

step "What was built"
du -sh "$BUNDLE" | sed 's/^/    bundle:  /'
du -h "$ARCHIVE" | sed 's/^/    archive: /'
echo "    needs:   glibc ${GLIBC:-?} or newer"

echo
echo "Built $ARCHIVE"
echo "Hand it round with '$OUT/READ ME FIRST (Linux).txt'."
