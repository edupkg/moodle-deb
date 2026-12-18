#!/bin/sh
# Fresh-install test. Runs inside a clean Debian container (see smoke-test.sh).
# No systemd here, so services are started with "service".
set -eu
. /tests/lib.sh

step "database server ($DB)"
apt-get update -qq
start_db_server

step "install packages ($WEB, MODE=$MODE)"
install_moodle /dist

step "check files, permissions and debconf"
test -f /etc/moodle/config.php || fail "config.php not created"
[ "$(stat -c %U:%G:%a /etc/moodle/config.php)" = root:www-data:640 ] || fail "config.php mode"
[ "$(stat -c %U:%G /var/lib/moodle)" = www-data:www-data ] || fail "dataroot owner"
[ "$(stat -c %U /usr/share/moodle/public/index.php)" = root ] || fail "code owner"
test -f /etc/php/$PHP_VERSION/fpm/pool.d/moodle.conf || fail "FPM pool missing"
if [ "$MODE" = dbconfig ]; then
    [ "$(stat -c %U:%G:%a /etc/moodle/config-db.php)" = root:www-data:640 ] || fail "config-db.php mode"
    grep -q "Moodle site created\|site created" /tmp/apt-moodle-dist.log || fail "postinst did not create the site"
    [ -z "$(debconf_value moodle/admin-password)" ] || fail "admin password left in debconf"
    echo "ok   dbconfig-common wrote config-db.php; site created; password cleared from debconf"
else
    test ! -e /etc/moodle/config-db.php || fail "config-db.php written although dbconfig-common was declined"
    echo "ok   no config-db.php in manual mode"
fi
grep -q "^\$CFG->wwwroot   = 'http://localhost';" /etc/moodle/config.php || fail "wwwroot not set"
echo "ok   files and permissions"

step "start PHP-FPM and $WEB"
start_web

step "HTTP checks"
check "front page"          /                         303
grep -qi "^location: http://localhost/login/index.php" /tmp/headers || fail "front page does not redirect to login"
check "login page"          /login/index.php          200 "Smoke Test"
check "slash arguments"     /lib/javascript.php/-1/lib/javascript-static.js 200 "M.util"
check "router (r.php)"      /r.php/api/rest/v2/openapi.json 200
code=$(curl -s -o /dev/null -w '%{http_code}' http://localhost/mod/forum/db/install.xml)
case "$code" in 403|404) echo "ok   internal file blocked ($code)" ;; *) fail "db/install.xml returned $code" ;; esac
code=$(curl -s -o /dev/null -w '%{http_code}' http://localhost/.htaccess-test)
case "$code" in 403|404) echo "ok   hidden file blocked ($code)" ;; *) fail "hidden file returned $code" ;; esac

step "login as admin"
rm -f /tmp/jar
token=$(curl -s -c /tmp/jar http://localhost/login/index.php | sed -n 's/.*name="logintoken" value="\([^"]*\)".*/\1/p' | head -n1)
[ -n "$token" ] || fail "no login token"
curl -s -b /tmp/jar -c /tmp/jar -D /tmp/loginheaders -o /tmp/loginbody \
    --data-urlencode "username=admin" --data-urlencode "password=$ADMIN_PASSWORD" \
    --data-urlencode "logintoken=$token" http://localhost/login/index.php
curl -s -L -b /tmp/jar -c /tmp/jar http://localhost/admin/index.php > /tmp/body
grep -q "<title>[^<]*Administration" /tmp/body || {
    echo "login response:"; grep -i "^location\|^HTTP" /tmp/loginheaders
    grep -o '<title>[^<]*' /tmp/body; grep -o 'class="alert[^>]*>[^<]*' /tmp/loginbody | head -3
    fail "admin login did not work"; }
echo "ok   admin can log in"

step "CLI checks"
rc=$(upgrade_pending_status)
[ "$rc" = 0 ] || fail "upgrade --is-pending returned $rc on a fresh site"
echo "ok   no upgrade pending"
timeout 600 runuser -u www-data -- php$PHP_VERSION /usr/share/moodle/admin/cli/cron.php --keep-alive=0 >/tmp/cron.log 2>&1 \
    || { tail -30 /tmp/cron.log; fail "cron"; }
echo "ok   cron run completed"

step "the package never touches the admin's own maintenance mode"
moodle-cli maintenance --enable >/dev/null
apt_install /tmp/reinstall.log --reinstall /dist/moodle_*.deb
check_maintenance "admin maintenance kept across a package reinstall"
[ "$(maintenance_status)" = admin ] || fail "maintenance status should be admin"
moodle-cli maintenance --disable >/dev/null
check "site back after the admin ends maintenance" /login/index.php 200
echo "ok   admin maintenance respected"

step "dpkg-reconfigure keeps manual changes"
sed -i "s|^\$CFG->wwwroot .*|\$CFG->wwwroot   = 'http://127.0.0.1';|" /etc/moodle/config.php
dpkg-reconfigure -f noninteractive moodle >/tmp/reconfigure.log 2>&1 || { tail -20 /tmp/reconfigure.log; fail "dpkg-reconfigure"; }
grep -q "^\$CFG->wwwroot   = 'http://127.0.0.1';" /etc/moodle/config.php || fail "reconfigure reverted wwwroot"
grep -q "creating the Moodle site" /tmp/reconfigure.log && fail "reconfigure tried to create the site again"
check_eventually "site after reconfigure" /login/index.php 303
echo "ok   wwwroot edit kept, site not recreated"

step "remove and purge"
apt-get purge -y -qq "moodle-$WEB" moodle >/tmp/purge.log 2>&1 || { tail -30 /tmp/purge.log; fail "purge"; }
test ! -e /etc/moodle/config.php || fail "config.php left after purge"
test ! -e /etc/moodle/config-db.php || fail "config-db.php left after purge"
test -d /var/lib/moodle || fail "site data deleted by purge"
echo "ok   purge removed config and kept site data"

printf '\nPASS: %s + %s (%s)\n' "$WEB" "$DB" "$MODE"
