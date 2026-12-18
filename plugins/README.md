# Packaged plugins

Each `<component>.conf` file here is built as a `moodle-plugin-<type>-<name>`
package by `scripts/build-plugin.sh <component>` (or `make plugins`).

```sh
# plugins/block_xp.conf
COMPONENT=block_xp
# Optional: pin a plugin version (default: the newest release for the track)
#VERSION=2026100300
```

Package only plugins the project is ready to follow for security updates.
Anything else can be installed locally with `moodle-plugin install`.
