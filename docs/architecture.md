# Design decisions

## Scope

- **LTS only, Debian stable only.** One upstream branch per Debian release
  keeps the work small and predictable.
- **Moodle 4.5 LTS is not packaged**: it supports PHP 8.1–8.3, and Debian 13
  ships PHP 8.4. Moodle 5.3 LTS (PHP 8.3–8.4) is the first track.
- **One branch per track.** `main` follows the newest LTS. When a new LTS
  arrives, the old one moves to `track/<version>` and gets security releases
  until upstream support ends. `track.env` holds what differs per track.

## File layout

| Path | Owner | Why |
|---|---|---|
| `/usr/share/moodle` | root, read-only | dpkg owns the code; a web compromise cannot modify it |
| `/usr/share/moodle/public` | | web root (Moodle 5.1+ layout): nothing else is exposed |
| `/etc/moodle/config.php` | root:www-data 0640 | created from a template on first install, **not a conffile**; only its `wwwroot` line is updated, from debconf |
| `/etc/moodle/config-db.php` | root:www-data 0640 | database connection, written by dbconfig-common (managed through ucf) |
| `/usr/share/moodle/config.php` | symlink | Moodle looks for config.php here |
| `/var/lib/moodle` | www-data 2770 | `$CFG->dataroot`; never deleted, not even on purge |
| `/var/cache/moodle` | www-data 2770 | `$CFG->localcachedir`; deleted on purge |

`config.php` ends with `require_once('/usr/share/moodle/lib/setup.php')`, an
absolute path: through the symlink, `__DIR__` would point to `/etc/moodle`.

The third-party PHP libraries are bundled upstream in `public/lib`, so there
is no Composer step. Development files (JS tooling, linters configs) are
excluded through `debian/install-excludes`. File modes are normalised:
everything runs through the PHP interpreter.

## Installation questions (debconf and dbconfig-common)

- **Database: dbconfig-common**, the standard Debian tool for this. It
  creates the database and its user (PostgreSQL or MariaDB, local or remote)
  and writes `/etc/moodle/config-db.php`, which `config.php` includes. On
  purge, it offers to drop the database. Admins who decline it set the
  connection in `config.php` instead; a `config-db.php` left from an earlier
  dbconfig-common setup is then renamed so it cannot override them.
- **Site URL: debconf.** `config.php` is the reference: the config script
  reads `wwwroot` from it before asking, and postinst rewrites only that
  line. Manual edits are never reverted (Debian Policy 10.7.3).
- **Site creation: optional debconf questions**, asked on first install (or
  on `dpkg-reconfigure` while the database is empty). The postinst runs
  Moodle's `install_database` through `/usr/lib/moodle/install-site.php`,
  which reads the admin password from stdin so it never appears in the
  process list. The password is removed from the debconf database right
  after it is read, whatever the outcome.
- **Questions loop safely.** A wrong URL or a password that is too weak or
  mistyped is asked again in interactive frontends; with a non-interactive
  frontend the scripts never loop.
- **Everything can be preseeded.** Without a password the site is not
  created and the postinst prints the next steps.
- The postinst decides what to do from the actual database state
  (`/usr/lib/moodle/site-status.php`: installed, empty or unreachable), not
  from the dpkg arguments, so install, upgrade and reconfigure share one
  code path.
- Templates are translatable with po-debconf (`debian/po/templates.pot`).

## PHP and web servers

- A **dedicated PHP-FPM pool** (`/run/php/moodle-fpm.sock`) holds Moodle's
  PHP settings (`max_input_vars = 5000`...), so the global `php.ini` is left
  alone. `mod_php` is not used: it needs Apache's prefork MPM, and nginx
  cannot use it.
- **nginx and Apache get the same rules**: slash arguments (`PATH_INFO`), PHP
  through the pool, and denied access to hidden and internal files.
- **Nothing is enabled automatically.** Enabling a site would take over port
  80 on a server that may already host other sites.
- `$CFG->routerconfigured = false`: Moodle routes stay under `/r.php/...`,
  which works without rewrite rules.

## Cron

`moodle-cron.timer` runs `admin/cli/cron.php` every minute as www-data
(`Type=oneshot`, so runs never overlap). It is **installed disabled** because
it cannot work before the database exists. It is stopped during package
upgrades, so it never runs against half-unpacked code, and restarted
afterwards if enabled.

## Upgrades

Moodle needs a database upgrade (`admin/cli/upgrade.php`) after most code
upgrades. That cannot be undone by apt, so:

- **Default (`MOODLE_AUTO_UPGRADE=no`):** postinst checks with
  `upgrade.php --is-pending` and prints a notice. The site stays in
  maintenance mode (below) until an admin runs `moodle-cli upgrade`.
- **Opt-in (`MOODLE_AUTO_UPGRADE=yes` in `/etc/default/moodle`):** postinst
  runs `moodle-cli upgrade --non-interactive`. A failure is reported but
  does not fail the package, so unattended-upgrades is not left with a
  half-configured package; the site stays in maintenance mode.

### Maintenance mode during upgrades

Without it, users would reach the site while dpkg replaces ~78,000 files,
and afterwards while new code runs against the old database (Moodle only
redirects *administrators* to its upgrade page; other users keep working).

The package uses Moodle's **CLI maintenance mode**: the file
`$CFG->dataroot/climaintenance.html`, which `setup.php` checks before
loading anything else. Web requests get it with HTTP 503, even on a
half-replaced code tree; CLI scripts, such as the upgrade, keep working.
`/usr/lib/moodle/package-maintenance` manages it:

| When | What |
|---|---|
| `moodle` preinst (upgrade) | turn it on before unpacking, with the helper of the version being replaced |
| `moodle-plugin-*` preinst | turn it on before the plugin code changes |
| postinst / trigger, nothing to upgrade | turn it off: the outage lasted as long as the unpack |
| postinst / trigger, automatic upgrade | upgrade, then off; kept on if the upgrade fails |
| postinst / trigger, notice mode | kept on until the admin runs `moodle-cli upgrade` |
| `moodle-cli upgrade` (as root) | turns it off once nothing is pending |
| `moodle-plugin install --no-upgrade` | turns it on (an upgrade is now pending) |

A state file (`/var/lib/moodle-package/maintenance`) records that the
package turned it on: **maintenance mode turned on by an admin is never
turned off by the package**. Moodle's own
`$CFG->dataroot/climaintenance.template.html` is used as the page if it
exists. The state file format must stay stable: the preinst of the next
version runs the helper of the installed one.
- **Moving to the next LTS is never automatic.** It needs a change to the
  APT sources; see the roadmap.

## Versioning

`<upstream>-<revision>~<suite><n>`, for example `5.3.2-1~trixie1`. The `~`
keeps it lower than any possible official Debian version.

## Plugins

Moodle's web installer is disabled (`$CFG->disableupdateautodeploy`): the
code tree belongs to dpkg. Plugins come in two ways.

**Packaged plugins (`moodle-plugin-<type>-<name>`).** Built by
`scripts/build-plugin.sh` from the Moodle plugins directory, for the plugins
listed in `plugins/*.conf`, with the template in `plugin-template/`.

- Versioned as the plugin's own `$plugin->version` (`2026100302-1~trixie1`),
  constrained to the track: `moodle (>= 5.3~), moodle (<< 5.4~)`. Plugin
  dependencies become package dependencies.
- **dpkg trigger:** plugin packages activate `moodle-db-upgrade`, which the
  `moodle` package is interested in. The database upgrade check runs once,
  after all packages of an apt run are in place (core and several plugins
  in one go = one upgrade), honouring `MOODLE_AUTO_UPGRADE`.
- Removing a package never deletes site data (that would delete
  activities). The postrm points to `uninstall_plugins --purge-missing`.
- The preinst refuses to install over a local copy of the same plugin.

**Local plugins (`moodle-plugin`).** For plugins nobody has packaged:

- The source copy lives in `/usr/local/share/moodle/plugins/<component>`
  (FHS: locally installed software). It is **copied** to its place in the
  code tree. Symlinks were rejected: Moodle's `javascript.php` resolves
  paths with `realpath()` and refuses files outside the code tree.
- dpkg never touches files it does not own, so deployed copies survive
  upgrades; postinst re-syncs them anyway, and the prerm takes them out on
  removal so dpkg can remove the code tree cleanly.
- If a package (core or plugin) starts shipping the same directory, the
  local copy is ignored with a warning.
- Plugin metadata is read by running `version.php` as **www-data**, never
  as root. Zip files are checked for path traversal before extraction.
  Downloads are checked against the directory's MD5.
- Plugin types and paths come from Moodle's own metadata
  (`lib/components.json` and each plugin's `db/subplugins.json`), so
  subplugin types (for example TinyMCE plugins) work.
- Removing a plugin that is installed in the site requires an explicit
  choice: `--uninstall` (Moodle deletes its data first, while the code is
  still there) or `--keep-data`.
- After any change, Moodle's caches are purged: Moodle caches its plugin
  list and would not see the change otherwise.
