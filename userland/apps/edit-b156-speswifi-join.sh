#!/bin/sh
# b156-speswifi-join: install upgraded /redwood/bin/speswifi (direct associate known[0] + scan EBUSY retry).
# Keeps clean m2v/0024 NegroniMetal and temporary Instagram appopen for real connected feed test.
set -eu
cp research/speswifi "$M/redwood/bin/speswifi"
chmod 755 "$M/redwood/bin/speswifi"
rm -f "$M/private/var/tmp/speswifi.log"
: > "$M/private/var/db/negronimetal/metal.log"
chmod 666 "$M/private/var/db/negronimetal/metal.log"
echo "updated /redwood/bin/speswifi"
