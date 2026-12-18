#!/bin/sh
# Plugin test. Runs inside a clean Debian container (see plugins-test.sh).
# Needs network access: moodle-plugin downloads from the Moodle plugins directory.
set -eu
. /tests/lib.sh

LOCAL=/usr/local/share/moodle/plugins
PUBLIC=/usr/share/moodle/public

db_version() {
    runuser -u www-data -- php"$PHP_VERSION" /usr/lib/moodle/plugin-helper.php db-version "$1"
}
expect_fail() {  # expect_fail <description> <text the output must contain> <command...>
    desc=$1 text=$2; shift 2
    if "$@" >/tmp/out 2>&1; then cat /tmp/out; fail "$desc: should have failed"; fi
    grep -q "$text" /tmp/out || { cat /tmp/out; fail "$desc: expected '$text'"; }
    echo "ok   $desc"
}

step "site ($WEB + $DB)"
apt-get update -qq
start_db_server
install_moodle /dist
start_web

step "local plugin from the Moodle plugins directory"
moodle-plugin install mod_attendance
test -f "$LOCAL/mod_attendance/version.php" || fail "no source copy in $LOCAL"
test -f "$PUBLIC/mod/attendance/version.php" || fail "not deployed"
dpkg -S "$PUBLIC/mod/attendance" >/dev/null 2>&1 && fail "deployed copy must not belong to a package"
[ -n "$(db_version mod_attendance)" ] || fail "mod_attendance not installed in the site"
icon=$(cd "$PUBLIC/mod/attendance" && ls pix/*.svg pix/*.png 2>/dev/null | head -n1)
check "plugin file served" "/mod/attendance/$icon" 200
moodle-plugin list | grep -q "^mod_attendance .*local .*deployed" || { moodle-plugin list; fail "list"; }
echo "ok   installed, deployed, upgraded and listed"

step "local plugins survive a core package upgrade"
apt_install /tmp/reinstall.log --reinstall /dist/moodle_*.deb
test -f "$PUBLIC/mod/attendance/version.php" || fail "local plugin lost on core reinstall"
[ "$(upgrade_pending_status)" = 0 ] || fail "upgrade pending after core reinstall"
check "site after core reinstall (no maintenance left)" /login/index.php 200
echo "ok   still deployed, nothing pending"

step "packaged plugin: the trigger handles the database upgrade"
apt_install /tmp/xp.log /dist/plugins/moodle-plugin-block-xp_*.deb
grep -q "moodle: a Moodle database upgrade is required" /tmp/xp.log || fail "trigger did not report the upgrade"
[ "$(upgrade_pending_status)" = 2 ] || fail "upgrade should be pending"
check_maintenance "maintenance while the plugin upgrade is pending"
moodle-cli upgrade --non-interactive >/tmp/up.log 2>&1 || { tail -20 /tmp/up.log; fail "upgrade"; }
[ -n "$(db_version block_xp)" ] || fail "block_xp not installed in the site"
check "site back after the upgrade" /login/index.php 200
echo "ok   trigger notice and maintenance, then moodle-cli upgrade installed block_xp"

step "safety checks"
expect_fail "local install refused over a packaged plugin" "provided by package moodle-plugin-block-xp" \
    moodle-plugin install /zips/block_xp.zip
expect_fail "remove refused without --uninstall/--keep-data" "is installed in the site" \
    moodle-plugin remove mod_attendance
[ -n "$(db_version mod_attendance)" ] || fail "refused remove changed the site"
expect_fail "package refused over a local copy" "moodle-plugin remove --keep-data mod_attendance" \
    apt-get install -y /dist/plugins/moodle-plugin-mod-attendance_*.deb

step "switch a plugin from local to package, keeping its data"
moodle-plugin remove --keep-data mod_attendance
test ! -e "$LOCAL/mod_attendance" || fail "local copy left"
[ -n "$(db_version mod_attendance)" ] || fail "--keep-data lost the site data"
apt_install /tmp/att.log /dist/plugins/moodle-plugin-mod-attendance_*.deb
[ "$(dpkg -S "$PUBLIC/mod/attendance" | cut -d: -f1)" = moodle-plugin-mod-attendance ] || fail "not owned by the package"
[ "$(upgrade_pending_status)" = 0 ] || fail "upgrade pending after the switch"
echo "ok   now packaged, data kept"

step "remove a packaged plugin and its data"
apt-get remove -y -qq moodle-plugin-block-xp >/tmp/rm.log 2>&1 || { cat /tmp/rm.log; fail "apt remove"; }
grep -q "uninstall_plugins --purge-missing --run" /tmp/rm.log || fail "no hint after removal"
moodle-cli uninstall_plugins --show-missing | grep -q block_xp || fail "block_xp not reported missing"
moodle-cli uninstall_plugins --purge-missing --run >/tmp/purge-missing.log 2>&1 || { tail /tmp/purge-missing.log; fail "purge-missing"; }
[ -z "$(db_version block_xp)" ] || fail "block_xp data still in the site"
echo "ok   removed, then uninstalled with --purge-missing"

step "local plugin from a zip file, then --uninstall"
moodle-plugin install /zips/block_xp.zip
[ -n "$(db_version block_xp)" ] || fail "block_xp from zip not installed in the site"
moodle-plugin remove --uninstall block_xp
[ -z "$(db_version block_xp)" ] || fail "--uninstall left data"
test ! -e "$PUBLIC/blocks/xp" || fail "files left"
echo "ok   installed from zip; uninstalled and removed"

step "removing the moodle package takes local copies out of the code tree"
moodle-plugin install /zips/block_xp.zip --no-upgrade
apt-get remove -y -qq moodle-plugin-mod-attendance "moodle-$WEB" moodle >/tmp/rmcore.log 2>&1 || { tail -20 /tmp/rmcore.log; fail "apt remove moodle"; }
test ! -e "$PUBLIC/blocks/xp" || fail "deployed copy left in the code tree"
test ! -e /usr/share/moodle/public || fail "code tree not removed cleanly"
test -f "$LOCAL/block_xp/version.php" || fail "local plugin source deleted"
echo "ok   code tree removed cleanly, local plugin kept in $LOCAL"

printf '\nPASS: plugins (%s + %s)\n' "$WEB" "$DB"
