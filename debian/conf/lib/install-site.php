<?php
// Used by the moodle package's postinst: runs admin/cli/install_database.php
// with the administrator password read from standard input, so that it never
// appears in the process list. All other options are passed through.

if (isset($_SERVER['REMOTE_ADDR'])) {
    exit(1);
}

$password = rtrim((string) fgets(STDIN), "\r\n");
if ($password === '') {
    fwrite(STDERR, "install-site: no administrator password on standard input\n");
    exit(1);
}

$_SERVER['argv'][] = '--adminpass=' . $password;
$argv = $_SERVER['argv'];
$_SERVER['argc'] = $argc = count($argv);
unset($password);

require('/usr/share/moodle/admin/cli/install_database.php');
