#!/bin/sh
# Run lintian on the packages in dist/ (slow: the moodle package is large).
set -eu
cd "$(dirname "$0")/.."
. ./track.env
docker run --rm -v "$PWD:/src:ro" "moodle-deb-builder:$DEBIAN_SUITE" \
    sh -c 'cd /src/dist && lintian --tag-display-limit 0 \
        --suppress-tags-from-file /src/debian/lintian-suppress *.changes'
