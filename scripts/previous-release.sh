#!/bin/sh
# Print the upstream release just before the one in debian/changelog
# (used by CI for the upgrade test).
set -eu
cd "$(dirname "$0")/.."
. ./track.env
current=$(head -n1 debian/changelog | sed -E 's/^[^(]*\(([^-)]*)-.*/\1/')
git ls-remote --tags --refs "$UPSTREAM_REPO" "refs/tags/${UPSTREAM_TAG_PREFIX}*" \
    | sed 's#.*refs/tags/v##' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' \
    | sort -V | awk -v cur="$current" '$0 == cur { print prev; exit } { prev = $0 }'
