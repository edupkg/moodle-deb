# moodle-deb

Unofficial Debian packages of **Moodle LTS** for educational institutions.

- **Moodle:** LTS releases only. Current track: **5.3 LTS** (security support until October 2029).
- **Distribution:** Debian stable only. Current: **Debian 13 "trixie"** (PHP 8.4).
- **Web servers:** nginx and Apache, both through a dedicated PHP-FPM pool.
- **Databases:** PostgreSQL and MariaDB.

> These packages are not made or endorsed by Moodle HQ. "Moodle" is a
> registered trademark of Moodle Pty Ltd.

## Packages

| Package | Contents |
|---|---|
| `moodle` | Code in `/usr/share/moodle` (web root `public/`), `/etc/moodle/config.php`, data in `/var/lib/moodle`, PHP-FPM pool, `moodle-cron.timer`, `moodle-cli`. Installer questions create the database (dbconfig-common) and the site. |
| `moodle-nginx` | `snippets/moodle.conf` plus an example site (not enabled) |
| `moodle-apache2` | Virtual host using `mod_proxy_fcgi` (not enabled) |
| `moodle-plugin-*` | Selected plugins from the Moodle plugins directory (`plugins/*.conf`) |

Other plugins: `moodle-plugin install <component|zip>` installs them locally,
outside dpkg's files, and keeps them across upgrades.

## Install

```sh
curl -fsSL https://edupkg.github.io/setup.sh | sudo sh   # adds the signed APT repository
sudo apt install postgresql                               # or mariadb-server
sudo apt install moodle moodle-nginx                      # or moodle-apache2
```

See [edupkg.github.io](https://edupkg.github.io) for manual setup. Administrators: see [`debian/moodle.README.Debian`](debian/moodle.README.Debian),
installed as `/usr/share/doc/moodle/README.Debian`.

## Repository layout

```
track.env               the LTS track this branch packages (version, Debian suite, PHP)
debian/                 Debian packaging (control, rules, maintainer scripts)
  conf/                 files the packages install: config template, FPM pool,
                        Apache vhost, nginx snippet and site, /etc/default/moodle
  bin/moodle-cli        wrapper that runs admin/cli scripts as www-data
plugins/                plugins built as moodle-plugin-* packages
plugin-template/        Debian packaging template for those plugins
docker/                 clean Debian build environment
scripts/                fetch upstream, build, lint, detect new upstream releases
tests/                  container tests: fresh install and upgrade
docs/                   design decisions, maintainer guide, roadmap
.github/workflows/      CI (build + tests), the daily upstream release check, and the release
```

## Quick start (maintainers)

You need: `docker`, `git`, `curl`, `make`. Everything else runs in Debian containers.

```sh
make build          # fetch upstream and build into dist/   (~5 min)
make test           # fresh install: nginx + PostgreSQL     (WEB=apache2 DB=mariadb MODE=manual ...)
make test-all       # all web server/database combinations, with and without dbconfig-common
make build-prev     # build the previous release into dist-prev/
make test-upgrade   # upgrade dist-prev/ -> dist/, with and without MOODLE_AUTO_UPGRADE
make plugins        # build the moodle-plugin-* packages into dist/plugins/
make test-plugins   # moodle-plugin and plugin packages, end to end (needs network)
make lint           # lintian (slow, informational)
```

See [docs/maintainer-guide.md](docs/maintainer-guide.md) for the release process,
[docs/architecture.md](docs/architecture.md) for why things are the way they are, and
[docs/roadmap.md](docs/roadmap.md) for what comes next.
