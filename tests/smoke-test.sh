#!/bin/sh
# Install the packages from dist/ in a fresh Debian container, create a real
# Moodle site and check it over HTTP.
#
#   tests/smoke-test.sh <nginx|apache2> <postgresql|mariadb> [dbconfig|manual]
#
# dbconfig (default): the database and the site are created by the package,
# from preseeded debconf answers. manual: the admin declines dbconfig-common
# and sets up the database and the site by hand.
set -eu
cd "$(dirname "$0")/.."
. ./track.env

web=${1:?usage: $0 <nginx|apache2> <postgresql|mariadb>}
db=${2:?usage: $0 <nginx|apache2> <postgresql|mariadb>}
case "$web" in nginx|apache2) ;; *) echo "unknown web server: $web" >&2; exit 2 ;; esac
case "$db" in postgresql|mariadb) ;; *) echo "unknown database: $db" >&2; exit 2 ;; esac
mode=${3:-dbconfig}
case "$mode" in dbconfig|manual) ;; *) echo "unknown mode: $mode" >&2; exit 2 ;; esac

ls dist/moodle_*.deb >/dev/null

echo "=== smoke test: $web + $db ($mode) on $DEBIAN_IMAGE ==="
docker run --rm -e WEB="$web" -e DB="$db" -e MODE="$mode" -e PHP_VERSION="$PHP_VERSION" \
    -v "$PWD/dist:/dist:ro" -v "$PWD/tests:/tests:ro" \
    "$DEBIAN_IMAGE" sh /tests/in-container.sh
