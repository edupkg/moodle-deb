#!/bin/sh
# Upgrade test. Runs inside a clean Debian container (see upgrade-test.sh).
set -eu
. /tests/lib.sh

step "install previous packages (MODE=$MODE)"
apt-get update -qq
start_db_server
install_moodle /dist-prev
start_web
old=$(installed_version)
echo "installed Moodle $old"
check "login page (old)" /login/index.php 200 "Smoke Test"

step "unpack the new code: maintenance mode from the start"
sed -i "s/^MOODLE_AUTO_UPGRADE=.*/MOODLE_AUTO_UPGRADE=$AUTO/" /etc/default/moodle
# dpkg --unpack stops before configuration: the window in which old and new
# files are mixed during a normal upgrade.
dpkg --unpack /dist/moodle_*.deb "/dist/moodle-${WEB}_"*.deb >/tmp/unpack.log 2>&1 || { tail /tmp/unpack.log; fail "dpkg --unpack"; }
check_maintenance "maintenance page while unpacked"
[ "$(maintenance_status)" = package ] || fail "maintenance not owned by the package"

step "configure (MOODLE_AUTO_UPGRADE=$AUTO)"
apt_install /tmp/upgrade.log /dist/moodle_*.deb "/dist/moodle-${WEB}_"*.deb
new=$(installed_version)
echo "now Moodle $new"
[ "$old" != "$new" ] || fail "code was not upgraded"
grep -q "user modified\|Configuration file" /tmp/upgrade.log && fail "dpkg asked about a conffile"
grep -q "^\$CFG->wwwroot   = 'http://localhost';" /etc/moodle/config.php || fail "config.php was modified"

step "database upgrade"
if [ "$AUTO" = yes ]; then
    grep -q "moodle: database upgrade finished" /tmp/upgrade.log || fail "automatic upgrade did not run"
    echo "ok   postinst ran the database upgrade"
    [ "$(maintenance_status)" = off ] || fail "maintenance left on after the automatic upgrade"
    echo "ok   maintenance mode off"
else
    grep -q "moodle: a Moodle database upgrade is required" /tmp/upgrade.log || fail "no upgrade notice"
    echo "ok   postinst printed the upgrade notice"
    [ "$(upgrade_pending_status)" = 2 ] || fail "upgrade should be pending"
    echo "ok   upgrade pending until the admin acts"
    check_maintenance "users kept out while the upgrade is pending"
    moodle-cli upgrade --non-interactive >/tmp/dbupgrade.log 2>&1 || { tail -30 /tmp/dbupgrade.log; fail "moodle-cli upgrade"; }
    grep -q "maintenance mode turned off" /tmp/dbupgrade.log || fail "moodle-cli upgrade did not end maintenance"
    [ "$(maintenance_status)" = off ] || fail "maintenance still on"
    echo "ok   moodle-cli upgrade, then maintenance mode off"
fi
[ "$(upgrade_pending_status)" = 0 ] || fail "upgrade still pending"
echo "ok   no upgrade pending"

step "site works after upgrade"
check "login page (new)" /login/index.php 200 "Smoke Test"
check "slash arguments" /lib/javascript.php/-1/lib/javascript-static.js 200 "M.util"

printf '\nPASS: upgrade %s -> %s (%s + %s, auto=%s)\n' "$old" "$new" "$WEB" "$DB" "$AUTO"
