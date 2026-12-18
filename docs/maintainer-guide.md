# Maintainer guide

## A new upstream release of the track

Usually automatic:

1. The **Upstream release check** workflow runs daily. When a new tag
   `v5.3.N` appears, it adds a changelog entry and opens a pull request.
2. **CI** builds the packages and runs the fresh-install tests (2 web servers
   × 2 databases) and the upgrade tests (from the previous release, with and
   without `MOODLE_AUTO_UPGRADE`).
3. A maintainer reviews the upstream release notes and merges.
4. A maintainer runs the **Release** workflow (`gh workflow run release.yml`).
   It builds the packages, runs a fresh-install test, and creates the GitHub
   release `debian/<version>` (DEP-14: `~` becomes `_`) with the packages
   and an `apt.env` (`SUITE`, `COMPONENT`).
5. [edupkg.github.io](https://github.com/edupkg/edupkg.github.io) publishes
   the newest releases in the signed APT repository: right away if the
   `PAGES_DISPATCH_TOKEN` secret is set (a token allowed to run workflows in
   that repository), otherwise within the hour.

Pull requests opened with the default `GITHUB_TOKEN` do not trigger other
workflows. Add a fine-grained token or GitHub App token as the
`UPSTREAM_BOT_TOKEN` secret so CI runs on them.

By hand:

```sh
scripts/new-upstream.sh       # or: scripts/new-upstream.sh 5.3.3
make build test-all
make build-prev PREV=5.3.2 test-upgrade
git commit -am "New upstream release 5.3.3"
```

## Packaged plugins

Add `plugins/<component>.conf` (see `plugins/README.md`), then:

```sh
scripts/build-plugin.sh <component>     # or: make plugins (all of them)
make test-plugins
```

Plugin packages are built from the newest directory release that supports
the track, unless `VERSION` pins one. Rebuild them when the plugin has a new
release; package only plugins the team will follow for security fixes.

## Debconf templates

After changing `debian/moodle.templates`, regenerate the translation template
and ask translators to update their files:

```sh
docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/src" -w /src \
    moodle-deb-builder:trixie debconf-updatepo
```

## A packaging-only change

Increase the Debian revision (`5.3.2-2~trixie1`) with a new changelog entry
describing the change, then build and test as above.

## Security releases

Moodle publishes security fixes as regular point releases on a known
schedule. Target: packages published within 72 hours of the upstream
release. Watch https://moodle.org/security/.

## A new LTS track

1. Create `track/<old version>` from `main`.
2. On `main`: update `track.env`, the `php8.x` names in `debian/control`,
   `debian/moodle.install`, the FPM paths in the maintainer scripts and the
   systemd unit, and start a new changelog entry.
3. Read upstream's upgrade notes for changes in requirements and layout.
4. Write the LTS-to-LTS upgrade notes for administrators.

## A new Debian stable release

Same as a new track, changing `DEBIAN_SUITE`, `DEBIAN_IMAGE` and
`PHP_VERSION` in `track.env` and the PHP version in the packaging.
Check that the LTS supports the new PHP version first.

## Before the first public release

- Replace the placeholder maintainer address
  (`moodle-deb@example.invalid`) in `debian/control` and `debian/changelog`.
- Decide where the APT repository and its signing key live.
