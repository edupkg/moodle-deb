# Shared helpers for the in-container tests.
# Expects WEB, DB, PHP_VERSION and MODE (dbconfig: debconf + dbconfig-common,
# manual: the admin declines dbconfig-common and sets up the database).
export DEBIAN_FRONTEND=noninteractive

step() { printf '\n--- %s\n' "$*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

# apt_install <log> <packages or .deb files...>
apt_install() {
    log=$1; shift
    apt-get install -y -qq "$@" >"$log" 2>&1 || { tail -50 "$log"; fail "apt-get install $*"; }
    grep '^moodle' "$log" || true
}

ADMIN_PASSWORD='Sm0ke-Test!'

start_db_server() {
    case "$DB" in
        postgresql) apt_install /tmp/apt-db.log postgresql; service postgresql start ;;
        mariadb)    apt_install /tmp/apt-db.log mariadb-server; service mariadb start ;;
    esac
}

# Answers an administrator would give in the installer.
preseed() {
    case "$DB" in postgresql) dbctype=pgsql ;; mariadb) dbctype=mysql ;; esac
    if [ "$MODE" = dbconfig ]; then
        debconf-set-selections <<SEL
moodle moodle/wwwroot string http://localhost
moodle moodle/dbconfig-install boolean true
moodle moodle/database-type select $dbctype
moodle moodle/install-site boolean true
moodle moodle/site-fullname string Smoke Test
moodle moodle/site-shortname string smoke
moodle moodle/admin-email string admin@example.org
moodle moodle/admin-password password $ADMIN_PASSWORD
SEL
    else
        debconf-set-selections <<SEL
moodle moodle/wwwroot string http://localhost
moodle moodle/dbconfig-install boolean false
SEL
    fi
}

# Install the packages from a dist directory, with the answers above.
install_moodle() {
    preseed
    apt_install "/tmp/apt-moodle-$(basename "$1").log" curl "$1"/moodle_*.deb "$1/moodle-${WEB}_"*.deb
    if [ "$MODE" = manual ]; then
        create_database
        install_site
    fi
}

debconf_value() {
    echo "get $1" | debconf-communicate 2>/dev/null | sed 's/^[0-9]* *//'
}

# Manual mode only: what an admin who declined dbconfig-common does by hand.
create_database() {
    case "$DB" in
        postgresql)
            su postgres -c "psql -q -c \"CREATE USER moodle PASSWORD 'secret'\""
            su postgres -c "createdb -E UTF8 -O moodle moodle"
            dbtype=pgsql ;;
        mariadb)
            mariadb -e "CREATE DATABASE moodle DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
                        CREATE USER 'moodle'@'localhost' IDENTIFIED BY 'secret';
                        GRANT ALL ON moodle.* TO 'moodle'@'localhost';"
            dbtype=mariadb ;;
    esac
    sed -i -e "s/^\$CFG->dbtype .*/\$CFG->dbtype    = '$dbtype';/" \
           -e "s/'CHANGE-ME'/'secret'/" /etc/moodle/config.php
}

install_site() {
    moodle-cli install_database --agree-license --lang=en \
        --fullname="Smoke Test" --shortname=smoke \
        --adminuser=admin --adminpass="$ADMIN_PASSWORD" --adminemail=admin@example.org \
        >/tmp/install.log 2>&1 || { tail -40 /tmp/install.log; fail "install_database"; }
    tail -1 /tmp/install.log
}

start_web() {
    service "php$PHP_VERSION-fpm" start
    test -S /run/php/moodle-fpm.sock || fail "FPM socket missing"
    case "$WEB" in
        nginx)
            rm -f /etc/nginx/sites-enabled/default
            sed -i 's/server_name .*/server_name localhost;/' /etc/nginx/sites-available/moodle
            ln -sf ../sites-available/moodle /etc/nginx/sites-enabled/
            nginx -t 2>/dev/null
            service nginx start ;;
        apache2)
            a2dissite -q 000-default
            sed -i 's/ServerName .*/ServerName localhost/' /etc/apache2/sites-available/moodle.conf
            a2ensite -q moodle
            apache2ctl configtest 2>/dev/null
            service apache2 start ;;
    esac
}

# check <description> <path> <expected status> [text the body must contain]
check() {
    code=$(curl -s -D /tmp/headers -o /tmp/body -w "%{http_code}" "http://localhost$2")
    [ "$code" = "$3" ] || { grep -i "^location" /tmp/headers || head -c 600 /tmp/body; echo; fail "$1: $2 returned $code, expected $3"; }
    if [ -n "${4:-}" ]; then
        grep -q "$4" /tmp/body || { head -c 600 /tmp/body; echo; fail "$1: '$4' not in body"; }
    fi
    echo "ok   $1 ($2 -> $code)"
}

# Like check, for a change that takes effect asynchronously (PHP-FPM reload,
# OPcache revalidating a just-edited config.php): retry for up to 15 s.
check_eventually() {
    i=0
    while [ "$(curl -s -o /dev/null -w '%{http_code}' "http://localhost$2")" != "$3" ] && [ "$i" -lt 15 ]; do
        sleep 1; i=$((i + 1))
    done
    check "$@"
}

maintenance_status() {
    /usr/lib/moodle/package-maintenance status
}

# The site answers with the maintenance page (HTTP 503).
check_maintenance() {
    check "$1" /login/index.php 503 "maintenance"
}

upgrade_pending_status() {
    rc=0; moodle-cli upgrade --is-pending >/dev/null 2>&1 || rc=$?
    echo "$rc"
}

installed_version() {
    sed -n "s/^\$release *= *'\([^']*\)'.*/\1/p" /usr/share/moodle/public/version.php
}
