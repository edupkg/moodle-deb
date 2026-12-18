<?php
// Used by the moodle package's maintainer scripts. Prints:
//   installed  the database contains a Moodle site
//   empty      the database is reachable but has no tables yet
// and exits with status 1 if the database cannot be used.

define('CLI_SCRIPT', true);
define('CACHE_DISABLE_ALL', true);

if (isset($_SERVER['REMOTE_ADDR'])) {
    exit(1);
}

require('/usr/share/moodle/config.php');

echo $DB->get_tables() ? "installed\n" : "empty\n";
