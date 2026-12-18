# Roadmap

## Done: phase 1, packaging and tests

- [x] `moodle`, `moodle-nginx`, `moodle-apache2` for Moodle 5.3 LTS on Debian 13
- [x] Read-only code, protected config, data and cache in /var
- [x] Dedicated PHP-FPM pool, cron systemd timer, `moodle-cli`
- [x] Database upgrade handling (notice by default, `MOODLE_AUTO_UPGRADE=yes` opt-in)
- [x] Installer: dbconfig-common for the database, debconf for the site URL
      and for creating the site and its administrator (preseedable)
- [x] Maintenance mode during upgrades (unpack, pending database upgrade)
- [x] Plugins: `moodle-plugin` for local plugins, `moodle-plugin-*` packages
      built from the Moodle plugins directory, dpkg trigger for the database upgrade
- [x] Container tests: fresh install (nginx/Apache × PostgreSQL/MariaDB,
      with and without dbconfig-common), upgrade
- [x] CI and the daily upstream release check

## Phase 2, publishing

- [x] Signed APT repository at https://edupkg.github.io/debian, one
      component per track (`trixie moodle-5.3`), offline primary key
- [x] Release workflow: GitHub release with the packages; the site
      repository builds and signs the APT indexes
- [x] Install page and `setup.sh` (checks the key fingerprint)
- [ ] Upgrade tests from the version published in the repository
- [ ] `PAGES_DISPATCH_TOKEN` so releases appear in the repository at once

## Phase 3, administration comfort

- [ ] Translations of the debconf templates (Basque, Spanish, Catalan, Galician...)
- [ ] Test the interactive debconf dialogs (retry loops) with an expect script
- [ ] Daily check for new releases of packaged plugins (like the core upstream check)
- [ ] `moodle-plugin outdated` / `upgrade`: newer directory releases for local plugins
- [ ] Choose the set of packaged plugins with schools, and who maintains each
- [ ] `X-Accel-Redirect` (nginx) / `X-Sendfile` (Apache) for file serving
- [ ] Optional rewrite rules and `$CFG->routerconfigured = true`
- [ ] Man page for `moodle-cli`
- [ ] Test with systemd (cron timer, reloads) in a systemd container

## Phase 4, project

- [ ] Maintainer team and security response commitment (target: 72 h)
- [ ] Contact Moodle HQ about naming and trademark use
- [ ] Next LTS track and the LTS-to-LTS upgrade guide
