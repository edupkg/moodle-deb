#!/bin/sh
# Test plugin support: moodle-plugin (local plugins) and moodle-plugin-*
# packages, with the packages in dist/ and dist/plugins/.
#
#   tests/plugins-test.sh <nginx|apache2> <postgresql|mariadb>
#
# Needs network access (Moodle plugins directory) and a zip of block_xp in
# build/plugins/ (made by scripts/build-plugin.sh block_xp).
set -eu
cd "$(dirname "$0")/.."
. ./track.env

web=${1:?usage: $0 <nginx|apache2> <postgresql|mariadb>}
db=${2:?usage: $0 <nginx|apache2> <postgresql|mariadb>}
ls dist/moodle_*.deb dist/plugins/moodle-plugin-block-xp_*.deb \
   dist/plugins/moodle-plugin-mod-attendance_*.deb >/dev/null

zips=$(mktemp -d)
trap 'rm -rf "$zips"' EXIT
cp "$(ls build/plugins/block_xp-*.zip | sort -V | tail -n1)" "$zips/block_xp.zip"

echo "=== plugins test: $web + $db on $DEBIAN_IMAGE ==="
docker run --rm -e WEB="$web" -e DB="$db" -e MODE=dbconfig -e PHP_VERSION="$PHP_VERSION" \
    -v "$PWD/dist:/dist:ro" -v "$zips:/zips:ro" -v "$PWD/tests:/tests:ro" \
    "$DEBIAN_IMAGE" sh /tests/in-container-plugins.sh
