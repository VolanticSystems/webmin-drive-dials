#!/bin/sh
# Builds drive-dials.wbm.gz, to install from Webmin Configuration, Webmin Modules.
set -e
cd "$(dirname "$0")"
chmod 755 drive-dials/*.cgi drive-dials/measure.pl disk-usage/*.cgi
tar --owner=0 --group=0 --exclude=t -czf drive-dials.wbm.gz drive-dials disk-usage
echo "$(pwd)/drive-dials.wbm.gz"
