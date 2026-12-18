#!/bin/sh
# Build packages of an older upstream release of the track into dist-prev/,
# to test upgrades from it:  tests/build-previous.sh 5.3.1
#
# Once the APT repository is published, CI should instead upgrade from the
# version currently in the repository.
set -eu
cd "$(dirname "$0")/.."
version=${1:?usage: $0 <upstream version, e.g. 5.3.1>}

src=build/prev-src
rm -rf "$src" && mkdir -p "$src"
cp -a debian scripts docker track.env "$src/"
mkdir -p "$src/build"
[ -s "build/moodle_${version}.orig.tar.gz" ] && cp "build/moodle_${version}.orig.tar.gz" "$src/build/"
sed -i "1s/(\([^)]*\))/(${version}-1~trixie1)/" "$src/debian/changelog"
head -n1 "$src/debian/changelog"
DIST_DIR="$PWD/dist-prev" "$src/scripts/build.sh"
cp -n "$src/build/moodle_${version}.orig.tar.gz" build/ 2>/dev/null || true
