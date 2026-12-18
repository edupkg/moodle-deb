#!/bin/sh
# If upstream has a newer release of the track than debian/changelog, add a
# changelog entry for it and print the new version. Prints nothing if the
# package is up to date.
#
#   scripts/new-upstream.sh            newest release of the track
#   scripts/new-upstream.sh 5.3.3      a given release
set -eu
cd "$(dirname "$0")/.."
. ./track.env

current=$(head -n1 debian/changelog | sed -E 's/^[^(]*\(([^-)]*)-.*/\1/')
target=${1:-$(scripts/fetch-upstream.sh --latest)}
[ -n "$target" ] || { echo "could not find the latest upstream release" >&2; exit 1; }

if [ "$target" = "$current" ] || \
   [ "$(printf '%s\n%s\n' "$current" "$target" | sort -V | tail -n1)" = "$current" ]; then
    exit 0
fi

version="${target}-1~${DEBIAN_SUITE}1"
maintainer=$(sed -n '0,/^ -- /s/^ -- \(.*>\).*/\1/p' debian/changelog)
tmp=$(mktemp)
cat > "$tmp" <<ENTRY
moodle (${version}) ${DEBIAN_SUITE}; urgency=medium

  * New upstream release ${target}.
    https://moodledev.io/general/releases/${TRACK}/${target}

 -- ${maintainer}  $(LC_ALL=C date -R)

ENTRY
cat debian/changelog >> "$tmp"
mv "$tmp" debian/changelog
echo "$version"
