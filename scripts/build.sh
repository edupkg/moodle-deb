#!/bin/sh
# Build the source and binary packages in a clean Debian container.
# Results go to dist/ (or to $DIST_DIR).
set -eu
cd "$(dirname "$0")/.."
. ./track.env

scripts/fetch-upstream.sh

image="moodle-deb-builder:$DEBIAN_SUITE"
docker build -q -t "$image" --build-arg "DEBIAN_IMAGE=$DEBIAN_IMAGE" \
    -f docker/builder.Dockerfile docker >/dev/null

dist=$(realpath -m "${DIST_DIR:-dist}")
mkdir -p "$dist"
docker run --rm \
    --user "$(id -u):$(id -g)" -e HOME=/tmp \
    -v "$PWD:/src:ro" -v "$PWD/build:/build" -v "$dist:/dist" \
    "$image" sh -eu -c '
        version=$(dpkg-parsechangelog -l /src/debian/changelog -S Version)
        upstream=${version%-*}
        work=/build/work
        rm -rf "$work" && mkdir -p "$work"
        cp "/build/moodle_${upstream}.orig.tar.gz" "$work/"
        cd "$work"
        tar -xzf "moodle_${upstream}.orig.tar.gz"
        cp -a /src/debian "moodle-${upstream}/"
        cd "moodle-${upstream}"
        dpkg-buildpackage -us -uc
        cd ..
        find /dist -maxdepth 1 -type f -delete
        cp *.deb *.dsc *.debian.tar.* *.buildinfo *.changes *.orig.tar.gz /dist/
    '
ls -lh "$dist"/*.deb
