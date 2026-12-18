<?php
// Helper for moodle-plugin and for building moodle-plugin-* packages.
// Prints tab-separated values; errors go to stderr with exit status 1.
//
//   branch     [--root=DIR]                     "5.3<TAB>2026100502.00"
//   types      [--root=DIR]                     "type<TAB>absolute dir" lines
//   inspect    DIR                              plugin metadata from version.php
//   resolve    COMPONENT [VERSION] --branch=X.Y [--cache=FILE]
//                                               "version<TAB>release<TAB>url<TAB>md5"
//   download   URL MD5 OUTFILE
//   extract    ZIP DESTDIR                      prints the plugin directory
//   db-version COMPONENT                        version installed in the site DB
//
// "inspect" runs the plugin's version.php: run it as the web server user,
// which runs the plugin's code anyway.

if (isset($_SERVER['REMOTE_ADDR'])) {
    exit(1);
}

const PLUGLIST_URL = 'https://download.moodle.org/api/1.3/pluglist.php';
const PLUGLIST_MAX_AGE = 3600;

function fail(string $message): never {
    fwrite(STDERR, "plugin-helper: $message\n");
    exit(1);
}

function option(array &$args, string $name, ?string $default = null): ?string {
    foreach ($args as $i => $arg) {
        if (str_starts_with($arg, "--$name=")) {
            unset($args[$i]);
            $args = array_values($args);
            return substr($arg, strlen($name) + 3);
        }
    }
    return $default;
}

function read_json(string $file): array {
    $data = json_decode((string) @file_get_contents($file), true);
    if (!is_array($data)) {
        fail("cannot read $file");
    }
    return $data;
}

function core_branch(string $root): array {
    $text = (string) @file_get_contents("$root/public/version.php");
    // $branch is the major version followed by a two-digit minor: '503' = 5.3.
    if (!preg_match("/^\\\$branch\\s*=\\s*'(\\d+)(\\d\\d)'/m", $text, $b) ||
            !preg_match('/^\$version\s*=\s*([0-9.]+)/m', $text, $v)) {
        fail("cannot read $root/public/version.php");
    }
    return [$b[1] . '.' . (int) $b[2], $v[1]];
}

// Plugin types and their directories: core types from lib/components.json,
// then subplugin types declared by installed plugins (repeated until no new
// type appears, as subplugins can have subplugins).
function plugin_types(string $root): array {
    $types = [];
    foreach (read_json("$root/lib/components.json")['plugintypes'] as $type => $dir) {
        $types[$type] = "$root/$dir";
    }
    $scanned = [];
    do {
        $found = false;
        foreach ($types as $typedir) {
            foreach (glob("$typedir/*/db/subplugins.json") ?: [] as $file) {
                if (isset($scanned[$file])) {
                    continue;
                }
                $scanned[$file] = true;
                $ownerdir = dirname($file, 2);
                $json = json_decode((string) file_get_contents($file), true) ?: [];
                if (!empty($json['subplugintypes'])) {
                    $subtypes = array_map(fn($d) => "$ownerdir/$d", $json['subplugintypes']);
                } else {
                    $subtypes = array_map(fn($d) => "$root/public/$d", $json['plugintypes'] ?? []);
                }
                foreach ($subtypes as $type => $dir) {
                    if (!isset($types[$type])) {
                        $types[$type] = $dir;
                        $found = true;
                    }
                }
            }
        }
    } while ($found);
    ksort($types);
    return $types;
}

function inspect(string $dir): array {
    if (!is_file("$dir/version.php")) {
        fail("no version.php in $dir");
    }
    define('MOODLE_INTERNAL', true);
    foreach (['MATURITY_ALPHA' => 50, 'MATURITY_BETA' => 100, 'MATURITY_RC' => 150,
              'MATURITY_STABLE' => 200, 'ANY_VERSION' => 'any'] as $name => $value) {
        define($name, $value);
    }
    $plugin = new stdClass();
    include("$dir/version.php");
    $component = (string) ($plugin->component ?? '');
    if (!preg_match('/^[a-z][a-z0-9]*_[a-z][a-z0-9_]*$/', $component)) {
        fail("invalid or missing \$plugin->component in $dir/version.php");
    }
    return [
        'component' => $component,
        'version' => (string) ($plugin->version ?? ''),
        'release' => (string) ($plugin->release ?? ''),
        'requires' => (string) ($plugin->requires ?? ''),
        'maturity' => (string) ($plugin->maturity ?? ''),
        'dependencies' => implode(',', array_keys((array) ($plugin->dependencies ?? []))),
    ];
}

function http_get(string $url, string $outfile): void {
    $out = fopen($outfile, 'wb') ?: fail("cannot write $outfile");
    $ch = curl_init($url);
    curl_setopt_array($ch, [
        CURLOPT_FILE => $out, CURLOPT_FOLLOWLOCATION => true, CURLOPT_FAILONERROR => true,
        CURLOPT_CONNECTTIMEOUT => 30, CURLOPT_TIMEOUT => 600,
        CURLOPT_USERAGENT => 'moodle-deb plugin helper',
    ]);
    $ok = curl_exec($ch);
    $error = curl_error($ch);
    fclose($out);
    if (!$ok) {
        @unlink($outfile);
        fail("download failed: $url: $error");
    }
}

function resolve(string $component, ?string $version, string $branch, string $cache): array {
    if (!is_file($cache) || filemtime($cache) < time() - PLUGLIST_MAX_AGE) {
        http_get(PLUGLIST_URL, "$cache.part");
        rename("$cache.part", $cache);
    }
    foreach (read_json($cache)['plugins'] as $plugin) {
        if ($plugin['component'] !== $component) {
            continue;
        }
        if (!empty($plugin['isPaid'])) {
            fail("$component is a paid plugin: download it yourself and install the zip file");
        }
        $candidates = array_filter($plugin['versions'], function ($v) use ($version, $branch) {
            if ($version !== null) {
                return (string) $v['version'] === $version;
            }
            return in_array($branch, array_column($v['supportedmoodles'], 'release'), true);
        });
        if (!$candidates) {
            fail($version !== null ? "$component has no version $version"
                : "$component has no release for Moodle $branch");
        }
        // Prefer stable releases, then the newest.
        usort($candidates, fn($a, $b) =>
            [($a['maturity'] ?? 0) >= 200, (int) $a['version']] <=> [($b['maturity'] ?? 0) >= 200, (int) $b['version']]);
        $v = end($candidates);
        return [(string) $v['version'], (string) $v['release'], $v['downloadurl'], $v['downloadmd5']];
    }
    fail("$component not found in the Moodle plugins directory");
}

function extract_zip(string $zipfile, string $dest): string {
    $zip = new ZipArchive();
    if ($zip->open($zipfile) !== true) {
        fail("$zipfile is not a valid zip file");
    }
    for ($i = 0; $i < $zip->numFiles; $i++) {
        $name = $zip->getNameIndex($i);
        if ($name === false || str_starts_with($name, '/') || str_contains($name, '\\') ||
                preg_match('#(^|/)\.\.(/|$)#', $name)) {
            fail("unsafe path in zip file: $name");
        }
    }
    $zip->extractTo($dest) || fail("cannot extract $zipfile");
    $zip->close();
    if (is_file("$dest/version.php")) {
        return $dest;
    }
    $dirs = array_values(array_filter(glob("$dest/*") ?: [], 'is_dir'));
    if (count($dirs) === 1 && is_file("{$dirs[0]}/version.php")) {
        return $dirs[0];
    }
    fail("$zipfile does not contain a single Moodle plugin");
}

$args = array_slice($argv, 1);
$command = array_shift($args);
$root = option($args, 'root', '/usr/share/moodle');

switch ($command) {
    case 'branch':
        echo implode("\t", core_branch($root)), "\n";
        break;
    case 'types':
        foreach (plugin_types($root) as $type => $dir) {
            echo "$type\t$dir\n";
        }
        break;
    case 'inspect':
        foreach (inspect($args[0] ?? fail('usage: inspect DIR')) as $key => $value) {
            echo "$key\t$value\n";
        }
        break;
    case 'resolve':
        $branch = option($args, 'branch') ?? core_branch($root)[0];
        $cache = option($args, 'cache', sys_get_temp_dir() . '/moodle-pluglist.json');
        $component = $args[0] ?? fail('usage: resolve COMPONENT [VERSION]');
        echo implode("\t", resolve($component, $args[1] ?? null, $branch, $cache)), "\n";
        break;
    case 'download':
        [$url, $md5, $out] = $args + [null, null, null];
        $out ?? fail('usage: download URL MD5 OUTFILE');
        http_get($url, $out);
        if (md5_file($out) !== $md5) {
            unlink($out);
            fail("checksum mismatch for $url");
        }
        break;
    case 'extract':
        echo extract_zip($args[0] ?? fail('usage: extract ZIP DEST'), $args[1] ?? fail('usage: extract ZIP DEST')), "\n";
        break;
    case 'db-version':
        define('CLI_SCRIPT', true);
        require("$root/config.php");
        echo (string) get_config($args[0] ?? fail('usage: db-version COMPONENT'), 'version'), "\n";
        break;
    default:
        fail('unknown command; see the comment at the top of this file');
}
