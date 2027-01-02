#!/bin/sh
# b173-home-telonly: 1-variable split (telemetry ON, SPES_METAL_WORK OFF).
set -eu
n="$M/private/var/db/negronimetal"
touch "$n/telemetry"
: > "$n/metal.log"
chmod 666 "$n/metal.log"
printf 'TU_DEBUG=noconform,sysmem\nTU_SPES_FB_FLUSH=2\nSPES_FAST_CLEAR=1\nSPES_NO_REPLAY=1\n' > "$n/env"
echo "set telemetry ON, SPES_METAL_WORK OFF"
