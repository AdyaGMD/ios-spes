#!/bin/sh
# b105-home-unsafe: Home Screen/Library/Switcher on all74.img with NEGRONIMETAL_POLICY=unsafe
# Measures cost of m2v ContainmentPolicy::Contained + GuestIsolation::On shader bounds checks
n="$M/private/var/db/negronimetal"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
rm -rf "$n/cache"
printf 'TU_DEBUG=noconform,sysmem\nNEGRONIMETAL_POLICY=unsafe\n' > "$n/env"
cat "$n/env"
