#!/bin/sh
# b129-restore-bar: restore authentic iOS Home Indicator swipe bar (drop SPES_FAST_BAR=1)
n="$M/private/var/db/negronimetal"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
touch "$n/telemetry"
printf 'TU_DEBUG=noconform,sysmem\nSPES_FAST_CLEAR=1\nSPES_METAL_WORK=1\n' > "$n/env"
cat "$n/env"
