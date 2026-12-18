#!/bin/sh
# Build a moodle-plugin-* package from the Moodle plugins directory, in a
# clean Debian container. Results go to dist/plugins/ (or $DIST_DIR/plugins).
#
#   scripts/build-plugin.sh block_xp     uses plugins/block_xp.conf
#   scripts/build-plugin.sh --all        every plugins/*.conf
set -eu
cd "$(dirname "$0")/.."
. ./track.env

[ -n "${1:-}" ] || { echo "usage: $0 <component> | --all" >&2; exit 2; }
if [ "$1" = --all ]; then
    # shellcheck disable=SC2046 # component names contain no spaces
    set -- $(for f in plugins/*.conf; do basename "$f" .conf; done)
fi

scripts/fetch-upstream.sh >/dev/null   # its metadata gives the plugin type paths
image="moodle-deb-builder:$DEBIAN_SUITE"
docker build -q -t "$image" --build-arg "DEBIAN_IMAGE=$DEBIAN_IMAGE" \
    -f docker/builder.Dockerfile docker >/dev/null

dist=$(realpath -m "${DIST_DIR:-dist}")/plugins
mkdir -p "$dist" build/plugins

for component; do
    conf=plugins/$component.conf
    [ -f "$conf" ] || { echo "no $conf" >&2; exit 1; }
    COMPONENT='' VERSION=''
    # shellcheck disable=SC1090 # plugins/<component>.conf
    . "./$conf"
    [ "$COMPONENT" = "$component" ] || { echo "$conf: COMPONENT must be $component" >&2; exit 1; }
    echo "=== $component"
    docker run --rm \
        --user "$(id -u):$(id -g)" -e HOME=/tmp \
        -e COMPONENT="$COMPONENT" -e VERSION="$VERSION" \
        -e TRACK="$TRACK" -e SUITE="$DEBIAN_SUITE" \
        -v "$PWD:/src:ro" -v "$PWD/build:/build" -v "$dist:/dist" \
        "$image" sh /src/scripts/build-plugin-in-container.sh
done
ls -lh "$dist"/*.deb
