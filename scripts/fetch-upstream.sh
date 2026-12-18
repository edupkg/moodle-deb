#!/bin/sh
# Download a Moodle release as build/moodle_<version>.orig.tar.gz.
#
#   scripts/fetch-upstream.sh            the version in debian/changelog
#   scripts/fetch-upstream.sh 5.3.2      a given version
#   scripts/fetch-upstream.sh --latest   print the newest release of the track
set -eu
cd "$(dirname "$0")/.."
. ./track.env

latest_release() {
    git ls-remote --tags --refs "$UPSTREAM_REPO" "refs/tags/${UPSTREAM_TAG_PREFIX}*" \
        | sed 's#.*refs/tags/v##' \
        | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' \
        | sort -V | tail -n1
}

changelog_version() {
    # "moodle (5.3.2-1~trixie1) trixie; ..." -> 5.3.2
    head -n1 debian/changelog | sed -E 's/^[^(]*\(([^-)]*)-.*/\1/'
}

case "${1:-}" in
    --latest) latest_release; exit 0 ;;
    "") version=$(changelog_version) ;;
    *) version=$1 ;;
esac

mkdir -p build
orig="build/moodle_${version}.orig.tar.gz"
if [ -s "$orig" ]; then
    echo "$orig already present"
else
    url="$UPSTREAM_REPO/archive/refs/tags/v${version}.tar.gz"
    echo "Downloading $url"
    curl -fsSL --retry 3 -o "$orig.part" "$url"
    gzip -t "$orig.part"
    mv "$orig.part" "$orig"
fi
sha256sum "$orig"
