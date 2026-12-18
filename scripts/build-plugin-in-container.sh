#!/bin/sh
# Runs inside the builder container (see build-plugin.sh).
# Expects COMPONENT, VERSION (may be empty), TRACK and SUITE.
set -eu

helper() { php /src/debian/conf/lib/plugin-helper.php "$@"; }
TAB=$(printf '\t')
field() { printf '%s\n' "$2" | sed -n "s/^$1$TAB//p"; }
# Escape a value for the right-hand side of a sed s|...|...| expression.
esc() { printf '%s' "$1" | sed 's/[|&\\]/\\&/g'; }

# Moodle's metadata (plugin types and their paths) from the upstream tarball.
upstream=$(dpkg-parsechangelog -l /src/debian/changelog -S Version)
upstream=${upstream%-*}
root=/build/plugin-root-$upstream
if [ ! -f "$root/lib/components.json" ]; then
    mkdir -p "$root"
    tar -xzf "/build/moodle_${upstream}.orig.tar.gz" -C "$root" --strip-components=1 \
        --wildcards '*/lib/components.json' '*/public/version.php' '*/db/subplugins.json'
fi

# shellcheck disable=SC2086 # $VERSION is empty or one word
found=$(helper resolve "$COMPONENT" $VERSION --branch="$TRACK" --cache=/build/pluglist.json)
IFS="$TAB" read -r version release url md5 <<FOUND
$found
FOUND

zip=/build/plugins/$COMPONENT-$version.zip
[ -s "$zip" ] || helper download "$url" "$md5" "$zip"

work=/build/plugins/work-$COMPONENT
rm -rf "$work" && mkdir -p "$work"
dir=$(helper extract "$zip" "$work/x")
info=$(helper inspect "$dir")
[ "$(field component "$info")" = "$COMPONENT" ] || { echo "zip contains $(field component "$info")" >&2; exit 1; }

type=${COMPONENT%%_*}
name=${COMPONENT#*_}
typedir=$(helper types --root="$root" | sed -n "s/^$type$TAB//p")
[ -n "$typedir" ] || { echo "unknown plugin type $type" >&2; exit 1; }
target=${typedir#"$root"/}/$name

package=moodle-plugin-$(echo "$COMPONENT" | tr _ -)
depends=
for dep in $(field dependencies "$info" | tr ',' ' '); do
    depends="$depends,\n         moodle-plugin-$(echo "$dep" | tr _ -)"
done
next_track=$(echo "$TRACK" | awk -F. '{ print $1 "." $2 + 1 }')
maintainer=$(sed -n '0,/^ -- /s/^ -- \(.*>\).*/\1/p' /src/debian/changelog)
debversion="${version}-1~${SUITE}1"

src=$work/$package-$version
mv "$dir" "$src"
tar -czf "$work/${package}_${version}.orig.tar.gz" -C "$work" "$package-$version"
cp -a /src/plugin-template/debian "$src/"
for f in control rules preinst postrm copyright; do
    sed -i -e "s|@PACKAGE@|$(esc "$package")|g" \
           -e "s|@COMPONENT@|$(esc "$COMPONENT")|g" \
           -e "s|@RELEASE@|$(esc "$release")|g" \
           -e "s|@TARGET@|$(esc "$target")|g" \
           -e "s|@TRACK@|$TRACK|g" -e "s|@NEXT_TRACK@|$next_track|g" \
           -e "s|@MAINTAINER@|$(esc "$maintainer")|g" \
           -e "s|@PLUGIN_DEPENDS@|$depends|g" "$src/debian/$f"
done
cat > "$src/debian/changelog" <<EOF
$package ($debversion) $SUITE; urgency=medium

  * Moodle plugin $COMPONENT, release $release ($version).

 -- $maintainer  $(LC_ALL=C date -R)
EOF

cd "$src"
dpkg-buildpackage -us -uc >"$work/build.log" 2>&1 || { tail -30 "$work/build.log"; exit 1; }
cd ..
rm -f /dist/"${package}"_*
cp ./*.deb /dist/
echo "built $package $debversion -> /usr/share/moodle/$target"
