#!/bin/sh
# Install the packages from dist-prev/, create a site, then upgrade to the
# packages in dist/ and check the database upgrade handling.
#
#   tests/upgrade-test.sh <nginx|apache2> <postgresql|mariadb> <no|yes>
#
# The last argument is MOODLE_AUTO_UPGRADE.
set -eu
cd "$(dirname "$0")/.."
. ./track.env

web=${1:?usage: $0 <nginx|apache2> <postgresql|mariadb> <no|yes>}
db=${2:?usage: $0 <nginx|apache2> <postgresql|mariadb> <no|yes>}
auto=${3:?usage: $0 <nginx|apache2> <postgresql|mariadb> <no|yes>}
ls dist-prev/moodle_*.deb dist/moodle_*.deb >/dev/null

echo "=== upgrade test: $web + $db, MOODLE_AUTO_UPGRADE=$auto ==="
docker run --rm -e WEB="$web" -e DB="$db" -e MODE=dbconfig -e AUTO="$auto" -e PHP_VERSION="$PHP_VERSION" \
    -v "$PWD/dist-prev:/dist-prev:ro" -v "$PWD/dist:/dist:ro" -v "$PWD/tests:/tests:ro" \
    "$DEBIAN_IMAGE" sh /tests/in-container-upgrade.sh
